#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::fs;
use std::path::{Path, PathBuf};

use hentai_core::{
    create_image_set_local_library, create_sync_handle, find_image_set_image_thumb,
    image_set_image_thumb_needs_generation, init_db_at_path, list_image_set_images, list_image_sets,
    store_image_set_image_thumb, sync_library, SyncScanMode,
};
use image::{ImageBuffer, Rgb};
use tempfile::TempDir;

struct Fixture {
    _temp: TempDir,
    runtime: tokio::runtime::Runtime,
    root: PathBuf,
    library_id: String,
}

impl Fixture {
    fn new(db_name: &str) -> Self {
        let temp = TempDir::new().expect("tempdir");
        let root = temp.path().join("pics");
        fs::create_dir_all(&root).expect("mkdir root");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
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
        write_solid_jpeg(&fixture.root.join("album/a.jpg"), 10, 20, 30);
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
        assert!(!jpeg.is_empty());
        assert_eq!(jpeg[0..2], [0xFF, 0xD8], "JPEG SOI");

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
