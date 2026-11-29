#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Artwork auto-catalog after Image set sync (ADR-0079 / #681).

mod common;

use std::fs;
use std::path::Path;

use hentai_core::{
    create_image_set_local_library, create_sync_handle, init_db_at_path, list_artworks,
    list_image_set_images, list_image_sets, sync_library, SyncScanMode,
};
use tempfile::TempDir;

struct Fixture {
    _temp: TempDir,
    runtime: tokio::runtime::Runtime,
    root: std::path::PathBuf,
    library_id: String,
}

impl Fixture {
    fn new(db_name: &str) -> Self {
        let temp = TempDir::new().expect("tempdir");
        let root = temp.path().join("pics");
        fs::create_dir_all(&root).expect("mkdir");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        let library_id = runtime.block_on(async {
            init_db_at_path(&temp.path().join(db_name))
                .await
                .expect("init");
            create_image_set_local_library(&root.to_string_lossy(), Some("Pics"))
                .await
                .expect("create")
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
        self.runtime
            .block_on(list_image_sets(&self.library_id))
            .expect("sets")
            .into_iter()
            .find(|s| s.relative_path == relative_path)
            .expect("set")
            .image_set_id
    }
}

fn write_jpg(path: &Path, tag: &[u8]) {
    fs::create_dir_all(path.parent().expect("parent")).expect("mkdir");
    fs::write(path, tag).expect("write");
}

#[test]
fn sync_auto_catalogs_pn_group_and_one_to_one() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_auto_catalog.sqlite");
        write_jpg(
            &fixture
                .root
                .join("album/131992113_p0-櫻木真乃.png"),
            b"p0",
        );
        write_jpg(
            &fixture
                .root
                .join("album/131992113_p1-櫻木真乃.png"),
            b"p1",
        );
        write_jpg(
            &fixture
                .root
                .join("album/119301095_p3-94. 孕ませ奴隷セレナ.png"),
            b"p3",
        );
        write_jpg(&fixture.root.join("album/loose.jpg"), b"loose");
        fixture.sync();

        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        assert_eq!(images.len(), 4);

        let by_name: std::collections::HashMap<&str, &str> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.as_str()))
            .collect();
        let p0 = by_name["131992113_p0-櫻木真乃.png"].to_string();
        let p1 = by_name["131992113_p1-櫻木真乃.png"].to_string();
        let p3 = by_name["119301095_p3-94. 孕ませ奴隷セレナ.png"].to_string();
        let loose = by_name["loose.jpg"].to_string();

        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("artworks");
        assert_eq!(artworks.len(), 3);

        let grouped = artworks
            .iter()
            .find(|a| a.title == "櫻木真乃")
            .expect("pn group");
        assert_eq!(grouped.page_image_ids, vec![p0.clone(), p1.clone()]);

        let single_pn = artworks
            .iter()
            .find(|a| a.title == "94. 孕ませ奴隷セレナ")
            .expect("pn single");
        assert_eq!(single_pn.page_image_ids, vec![p3.clone()]);

        let one_to_one = artworks
            .iter()
            .find(|a| a.title == "loose")
            .expect("1:1");
        assert_eq!(one_to_one.page_image_ids, vec![loose.clone()]);

        // Strategy A: already-owned images are not regrouped on later sync.
        write_jpg(
            &fixture
                .root
                .join("album/131992113_p2-櫻木真乃.png"),
            b"p2",
        );
        fixture.sync();
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images2");
        let p2 = images
            .iter()
            .find(|i| i.name == "131992113_p2-櫻木真乃.png")
            .expect("p2")
            .image_set_image_id
            .clone();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("artworks2");
        let still_grouped = artworks
            .iter()
            .find(|a| a.artwork_id == grouped.artwork_id)
            .expect("kept group");
        assert_eq!(
            still_grouped.page_image_ids,
            vec![p0, p1],
            "strategy A: owned pages stay put"
        );
        let new_page = artworks
            .iter()
            .find(|a| a.page_image_ids == vec![p2.clone()])
            .expect("new unowned p2 as own Artwork");
        assert_eq!(new_page.title, "櫻木真乃");
        assert_ne!(new_page.artwork_id, grouped.artwork_id);
        assert_eq!(artworks.len(), 4);
    });
}
