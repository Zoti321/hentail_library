#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::fs;
use std::path::{Path, PathBuf};

use std::sync::OnceLock;
use std::time::Duration;

use hentai_core::{
    connection, create_image_set_local_library, create_sync_handle, ensure_image_set_image_thumb,
    find_image_set_image_thumb, image_set_image_thumb_needs_generation, init_db_at_path,
    list_image_set_images, list_image_sets, store_image_set_image_thumb, sync_library,
    watch_image_set_image_thumb_events, ImageSetImageThumbEvent, SyncScanMode, ThumbnailPriority,
};
use image::{ImageBuffer, Rgb};
use sea_orm::ConnectionTrait;
use tempfile::TempDir;

struct Fixture {
    _temp: TempDir,
    runtime: &'static tokio::runtime::Runtime,
    root: PathBuf,
    library_id: String,
}

impl Fixture {
    fn new(db_name: &str) -> Self {
        // The process-wide thumbnail queue starts its workers once. Keep their
        // runtime alive across fixtures, just as the application does.
        static RUNTIME: OnceLock<tokio::runtime::Runtime> = OnceLock::new();
        let temp = TempDir::new().expect("tempdir");
        let root = temp.path().join("pics");
        fs::create_dir_all(&root).expect("mkdir root");
        let runtime = RUNTIME.get_or_init(|| tokio::runtime::Runtime::new().expect("runtime"));
        let library_id = runtime.block_on(async {
            init_db_at_path(&temp.path().join(db_name))
                .await
                .expect("init db");
            create_image_set_local_library(&root.to_string_lossy(), Some("Pics"))
                .await
                .expect("create image set library")
                .library_id
        });
        Self {
            _temp: temp,
            runtime,
            root,
            library_id,
        }
    }

    fn sync(&self) {
        self.runtime
            .block_on(sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(self.library_id.as_str()),
                vec![],
                |_| {},
            ))
            .expect("sync");
    }

    fn set_id(&self, relative_path: &str) -> String {
        self.runtime.block_on(async {
            list_image_sets(&self.library_id)
                .await
                .expect("sets")
                .into_iter()
                .find(|set| set.relative_path == relative_path)
                .expect("set exists")
                .image_set_id
        })
    }
}

fn write_solid_jpeg(path: &Path, r: u8, g: u8, b: u8) {
    fs::create_dir_all(path.parent().expect("parent")).expect("mkdir");
    let img: ImageBuffer<Rgb<u8>, Vec<u8>> = ImageBuffer::from_pixel(128, 96, Rgb([r, g, b]));
    img.save(path).expect("write jpeg");
}

#[test]
fn store_preview_thumb_for_image() {
    common::with_global_db(|| {
        let fixture = Fixture::new("image_set_image_thumb_store.sqlite");
        let path = fixture.root.join("album/a.jpg");
        fs::create_dir_all(path.parent().expect("parent")).expect("mkdir");
        ImageBuffer::from_pixel(1400, 900, Rgb([10_u8, 20, 30]))
            .save(path)
            .expect("large source image");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        assert_eq!(images.len(), 1);
        let image = &images[0];

        assert!(fixture
            .runtime
            .block_on(image_set_image_thumb_needs_generation(
                &fixture.library_id,
                image,
            ))
            .expect("needs"));

        let jpeg = fixture
            .runtime
            .block_on(store_image_set_image_thumb(&fixture.library_id, image))
            .expect("store")
            .expect("jpeg");
        assert_ne!(jpeg, [] as [u8; 0]);
        assert_eq!(jpeg[0..2], [0xFF, 0xD8], "JPEG SOI");
        let decoded = image::load_from_memory(&jpeg).expect("decode preview");
        assert_eq!(decoded.width(), 512);
        assert_eq!(decoded.height(), 329);

        let found = fixture
            .runtime
            .block_on(find_image_set_image_thumb(&image.image_set_image_id))
            .expect("find")
            .expect("row");
        assert_eq!(found.thumbnail, jpeg);
        assert!(!fixture
            .runtime
            .block_on(image_set_image_thumb_needs_generation(
                &fixture.library_id,
                image,
            ))
            .expect("needs after store"));

        // A full entity SELECT now fails, but the fingerprint projection must work.
        fixture.runtime.block_on(async {
            connection()
                .expect("connection")
                .execute_unprepared(
                    "ALTER TABLE image_set_image_thumbnails RENAME COLUMN thumbnail TO unavailable_blob",
                )
                .await
                .expect("hide BLOB column");
            assert!(find_image_set_image_thumb(&image.image_set_image_id)
                .await
                .is_err());
            assert!(!image_set_image_thumb_needs_generation(&fixture.library_id, image)
                .await
                .expect("fingerprint query without BLOB column"));
        });
    });
}

#[test]
fn needs_generation_when_carrier_fingerprint_changes() {
    common::with_global_db(|| {
        let fixture = Fixture::new("image_set_image_thumb_stale.sqlite");
        let path = fixture.root.join("album/a.jpg");
        write_solid_jpeg(&path, 1, 2, 3);
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let image = &images[0];
        fixture
            .runtime
            .block_on(store_image_set_image_thumb(&fixture.library_id, image))
            .expect("store")
            .expect("jpeg");

        // Overwrite file to change size/mtime fingerprint.
        write_solid_jpeg(&path, 200, 100, 50);
        assert!(fixture
            .runtime
            .block_on(image_set_image_thumb_needs_generation(
                &fixture.library_id,
                image,
            ))
            .expect("needs after rewrite"));
    });
}

#[test]
fn ensure_high_emits_ready_event() {
    common::with_global_db(|| {
        let fixture = Fixture::new("image_set_image_thumb_ready.sqlite");
        write_solid_jpeg(&fixture.root.join("album/a.jpg"), 40, 50, 60);
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let image_id = images[0].image_set_image_id.clone();
        let library_id = fixture.library_id.clone();

        let (ensured, ready) = fixture.runtime.block_on(async {
            let (sender, mut receiver) = tokio::sync::mpsc::unbounded_channel();
            let watch = watch_image_set_image_thumb_events(move |event| {
                let _ = sender.send(event);
                Ok(())
            });
            tokio::select! {
                biased;
                result = watch => panic!("thumbnail watch ended early: {result:?}"),
                pair = async {
                    let thumb = ensure_image_set_image_thumb(
                        &library_id, &image_id, ThumbnailPriority::High,
                    ).await.expect("ensure").expect("thumb");
                    let event = tokio::time::timeout(Duration::from_secs(5), receiver.recv())
                        .await.expect("Ready event").expect("watch active");
                    (thumb, event)
                } => pair,
            }
        });
        assert_ne!(ensured.thumbnail, [] as [u8; 0]);
        match ready {
            ImageSetImageThumbEvent::Ready {
                image_set_image_id,
                thumbnail,
            } => {
                assert_eq!(image_set_image_id, image_id);
                assert_eq!(thumbnail.as_deref(), Some(ensured.thumbnail.as_slice()));
            }
        }
    });
}
