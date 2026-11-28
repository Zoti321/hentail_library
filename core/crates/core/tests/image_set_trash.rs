#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Image set trash / restore / purge (ADR-0072).

mod common;

use std::fs;
use hentai_core::{
    count_trashed_image_sets, create_image_set_local_library, create_sync_handle, fetch_image_sets_page,
    init_db_at_path, is_image_set_trashed, list_image_set_workspace_images, list_image_sets,
    open_image_set_reader, purge_image_sets, restore_image_sets, set_image_set_images_excluded,
    sync_library, trash_image_sets, HentaiErrorCode, ImageSetFilterDto, ImageSetGroupingDto,
    ImageSetSortOptionDto, PageRequestDto, SyncScanMode,
};
use sea_orm::{ConnectionTrait, Statement};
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
        let album = root.join("album");
        fs::create_dir_all(&album).expect("mkdir album");
        fs::write(album.join("01.jpg"), b"jpg-a").expect("write a");
        fs::write(album.join("02.jpg"), b"jpg-b").expect("write b");
        let other = root.join("other");
        fs::create_dir_all(&other).expect("mkdir other");
        fs::write(other.join("x.jpg"), b"jpg-x").expect("write x");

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
            .expect("set in catalog")
            .image_set_id
    }

    fn try_set_id(&self, relative_path: &str) -> Option<String> {
        self.runtime.block_on(async {
            let db = hentai_core::connection().expect("db");
            let row = db
                .query_one(Statement::from_sql_and_values(
                    sea_orm::DatabaseBackend::Sqlite,
                    "SELECT image_set_id FROM image_sets \
                     WHERE library_id = ? AND relative_path = ?",
                    [
                        self.library_id.clone().into(),
                        relative_path.to_string().into(),
                    ],
                ))
                .await
                .expect("query");
            row.and_then(|r| r.try_get_by_index::<String>(0).ok())
        })
    }

    fn catalog_paths(&self) -> Vec<String> {
        self.runtime
            .block_on(list_image_sets(&self.library_id))
            .expect("list")
            .into_iter()
            .map(|s| s.relative_path)
            .collect()
    }

    fn paged_paths(&self) -> Vec<String> {
        self.runtime
            .block_on(fetch_image_sets_page(
                PageRequestDto {
                    page: 1,
                    page_size: 50,
                },
                ImageSetFilterDto {
                    library_id: self.library_id.clone(),
                    ..Default::default()
                },
                ImageSetSortOptionDto::default(),
                ImageSetGroupingDto::None,
            ))
            .expect("page")
            .items
            .into_iter()
            .map(|i| i.image_set.relative_path)
            .collect()
    }
}

#[test]
fn trash_hides_from_list_and_trashed_page_lists_it() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_hide.sqlite");
        fixture.sync();
        let album_id = fixture.set_id("album");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");

        assert!(!fixture.catalog_paths().contains(&"album".to_string()));
        assert!(fixture.paged_paths().contains(&"other".to_string()));
        let counts = fixture
            .runtime
            .block_on(count_trashed_image_sets())
            .expect("count");
        assert_eq!(counts.total, 1);
        assert!(
            fixture
                .runtime
                .block_on(is_image_set_trashed(&album_id))
                .expect("is trashed")
        );
    });
}

#[test]
fn restore_returns_set_to_catalog() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_restore.sqlite");
        fixture.sync();
        let album_id = fixture.set_id("album");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");
        fixture
            .runtime
            .block_on(restore_image_sets(vec![album_id.clone()]))
            .expect("restore");

        assert!(fixture.catalog_paths().contains(&"album".to_string()));
        assert!(
            !fixture
                .runtime
                .block_on(is_image_set_trashed(&album_id))
                .expect("is trashed")
        );
    });
}

#[test]
fn exclude_orthogonal_to_trash() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_exclude.sqlite");
        fixture.sync();
        let album_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_workspace_images(
                &fixture.library_id,
                &album_id,
            ))
            .expect("workspace");
        let first_id = images[0].image_set_image_id.clone();
        fixture
            .runtime
            .block_on(set_image_set_images_excluded(
                &fixture.library_id,
                &album_id,
                &[first_id.clone()],
                true,
            ))
            .expect("exclude");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");
        fixture
            .runtime
            .block_on(restore_image_sets(vec![album_id.clone()]))
            .expect("restore");

        let after = fixture
            .runtime
            .block_on(list_image_set_workspace_images(
                &fixture.library_id,
                &album_id,
            ))
            .expect("workspace after");
        let excluded = after
            .iter()
            .find(|i| i.image_set_image_id == first_id)
            .expect("image still there");
        assert!(excluded.excluded);
    });
}

#[test]
fn sync_does_not_resurrect_trashed_set() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_sync.sqlite");
        fixture.sync();
        let album_id = fixture.try_set_id("album").expect("id");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");
        assert!(fixture.root.join("album").exists());

        fixture.sync();

        assert!(!fixture.catalog_paths().contains(&"album".to_string()));
        assert!(
            fixture
                .runtime
                .block_on(is_image_set_trashed(&album_id))
                .expect("still trashed")
        );
        assert!(fixture.try_set_id("album").is_some());
    });
}

#[test]
fn sync_removes_trashed_set_when_folder_gone() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_orphan.sqlite");
        fixture.sync();
        let album_id = fixture.try_set_id("album").expect("id");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");
        fs::remove_dir_all(fixture.root.join("album")).expect("rm album");
        fixture.sync();

        assert!(fixture.try_set_id("album").is_none());
        let counts = fixture
            .runtime
            .block_on(count_trashed_image_sets())
            .expect("count");
        assert_eq!(counts.total, 0);
    });
}

#[test]
fn purge_removes_local_directory_and_record() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_purge.sqlite");
        fixture.sync();
        let album_id = fixture.try_set_id("album").expect("id");
        let album_path = fixture.root.join("album");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");
        let result = fixture
            .runtime
            .block_on(purge_image_sets(vec![album_id.clone()]))
            .expect("purge");
        assert_eq!(result.succeeded, 1);
        assert_eq!(result.failed, 0);
        assert!(!album_path.exists());
        assert!(fixture.try_set_id("album").is_none());
        assert!(fixture.root.join("other").exists());
    });
}

#[test]
fn reader_rejects_trashed_set() {
    common::with_global_db(|| {
        let fixture = Fixture::new("trash_reader.sqlite");
        fixture.sync();
        let album_id = fixture.set_id("album");

        fixture
            .runtime
            .block_on(trash_image_sets(vec![album_id.clone()]))
            .expect("trash");

        let err = fixture
            .runtime
            .block_on(open_image_set_reader(
                &fixture.library_id,
                &album_id,
                0,
            ))
            .expect_err("reader blocked");
        assert_eq!(err.code, HentaiErrorCode::Validation);
    });
}

#[test]
fn purge_rejects_set_not_in_trash() {
    common::with_global_db(|| {
        let fixture = Fixture::new("purge_reject.sqlite");
        fixture.sync();
        let album_id = fixture.set_id("album");

        let result = fixture
            .runtime
            .block_on(purge_image_sets(vec![album_id]))
            .expect("purge");
        assert_eq!(result.succeeded, 0);
        assert_eq!(result.failed, 1);
        assert!(fixture.root.join("album").exists());
    });
}