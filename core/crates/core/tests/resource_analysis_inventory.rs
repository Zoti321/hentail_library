#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::resource::FakeResourceAccess;
use hentai_core::resource_analysis::{
    check_library_resources_with, query_inventory, query_storage_accounting,
};
use hentai_core::{
    comic_id_from_path, create_remote_library, create_sync_handle, init_db_at_path, sync_library,
    SyncScanMode,
};
use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};
use std::fs;
use tempfile::TempDir;

#[test]
fn storage_accounting_distinct_counts_and_unknown_size() {
    common::with_local_library(
        "inventory_distinct.sqlite",
        &[("alpha.cbz", 3), ("beta.cbz", 7)],
        |library, runtime| {
            runtime.block_on(async {
                let summary = query_storage_accounting(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert_eq!(summary.catalog_entry_count, 2);
                assert_eq!(summary.resource_count, 2);
                assert_eq!(summary.file_count, 2);
                assert_eq!(summary.image_page_count, 10);
                assert!(summary.resource_total_size_known > 0);
                assert_eq!(summary.resource_total_size_unknown_count, 0);

                let db = hentai_core::connection().unwrap();
                db.execute(Statement::from_sql_and_values(
                    DatabaseBackend::Sqlite,
                    "UPDATE comics SET resource_size = 0 WHERE library_id = ?",
                    [library.library_id.clone().into()],
                ))
                .await
                .unwrap();

                let after = query_storage_accounting(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert_eq!(after.resource_total_size_unknown_count, 2);
                assert_eq!(after.resource_total_size_known, 0);
                assert_ne!(after.catalog_entry_count, after.image_page_count);
                assert_ne!(after.file_count, after.image_page_count);
            });
        },
    );
}

#[test]
fn shared_resource_deduped_by_location_key() {
    common::with_local_library(
        "inventory_dedupe.sqlite",
        &[("shared.cbz", 2)],
        |library, runtime| {
            runtime.block_on(async {
            let rows = query_inventory(Some(&library.library_id), true)
                .await
                .unwrap();
            assert_eq!(rows.len(), 1);
            let db = hentai_core::connection().unwrap();
            let path: String = db
                .query_one(Statement::from_sql_and_values(
                    DatabaseBackend::Sqlite,
                    "SELECT path FROM comics WHERE comic_id = ?",
                    [rows[0].catalog_entry_ids[0].clone().into()],
                ))
                .await
                .unwrap()
                .unwrap()
                .try_get("", "path")
                .unwrap();

            let ghost_id = format!("ghost_{}", &rows[0].catalog_entry_ids[0][..8]);
            db.execute(Statement::from_sql_and_values(
                DatabaseBackend::Sqlite,
                "INSERT INTO comics
                    (comic_id, library_id, path, resource_type, resource_size, last_updated_at, deleted_at)
                    VALUES (?, ?, ?, 'cbz', 5000, 1, NULL)",
                [
                    ghost_id.clone().into(),
                    library.library_id.clone().into(),
                    path.into(),
                ],
            ))
            .await
            .unwrap();
            db.execute(Statement::from_sql_and_values(
                DatabaseBackend::Sqlite,
                "INSERT INTO comic_meta (comic_id, title, title_sort_key, content_rating, page_count)
                    VALUES (?, 'ghost', 'ghost', 'general', 2)",
                [ghost_id.clone().into()],
            ))
            .await
            .unwrap();

            let summary = query_storage_accounting(Some(&library.library_id), true)
                .await
                .unwrap();
            assert_eq!(summary.catalog_entry_count, 2);
            assert_eq!(summary.resource_count, 1);
            assert_eq!(summary.file_count, 1);
            assert_eq!(summary.resource_total_size_known, 5000);

            let inventory = query_inventory(Some(&library.library_id), true).await.unwrap();
            assert_eq!(inventory.len(), 1);
            assert_eq!(inventory[0].catalog_entry_ids.len(), 2);
        });
        },
    );
}

#[test]
fn image_set_library_included_in_inventory() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let root = temp.path().join("pics");
        fs::create_dir_all(root.join("album")).expect("mkdir");
        fs::write(root.join("album/01.jpg"), b"img").expect("write");
        fs::write(root.join("album/02.jpg"), b"img").expect("write");
        fs::write(root.join("rootonly.jpg"), b"img").expect("write root");
        fs::create_dir_all(root.join("album/nested")).expect("mkdir nested");
        fs::write(root.join("album/nested/deep.jpg"), b"img").expect("write nested");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        let library_id = runtime.block_on(async {
            init_db_at_path(&temp.path().join("inventory_imageset.sqlite"))
                .await
                .expect("init db");
            let library =
                hentai_core::create_image_set_local_library(&root.to_string_lossy(), Some("Pics"))
                    .await
                    .expect("create image set library");
            sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(library.library_id.as_str()),
                vec![],
                |_| {},
            )
            .await
            .expect("sync");
            library.library_id
        });
        runtime.block_on(async {
            let summary = query_storage_accounting(Some(&library_id), true)
                .await
                .unwrap();
            // One Image set catalog entry; Unclassified rows are resources but not catalog entries.
            assert_eq!(summary.catalog_entry_count, 1);
            assert_eq!(summary.resource_count, 3);
            assert_eq!(summary.file_count, 4);
            assert_eq!(summary.image_page_count, 2);

            let rows = query_inventory(Some(&library_id), true).await.unwrap();
            assert_eq!(rows.len(), 3);
            assert!(rows.iter().any(|r| r.resource_kind == "image_set"));
            let unclassified: Vec<_> = rows
                .iter()
                .filter(|r| r.resource_kind == "unclassified")
                .collect();
            assert_eq!(unclassified.len(), 2);
            assert!(unclassified
                .iter()
                .any(|r| r.catalog_entry_ids == ["rootonly.jpg"]));
        });
    });
}

#[test]
fn remote_comic_scoped_in_storage_accounting() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&temp.path().join("inventory_remote.sqlite"))
                .await
                .expect("init db");
            let remote = create_remote_library(
                "https://nas.example/dav/comics",
                "alice",
                false,
                Some("Remote"),
            )
            .await
            .expect("remote library");
            let comic_path = "https://nas.example/dav/comics/issue.cbz";
            let comic_id = comic_id_from_path(comic_path);
            let db = hentai_core::connection().unwrap();
            db.execute(Statement::from_sql_and_values(
                DatabaseBackend::Sqlite,
                "INSERT INTO comics
                    (comic_id, library_id, path, resource_type, resource_size, last_updated_at, deleted_at)
                    VALUES (?, ?, ?, 'cbz', 12000, 1, NULL)",
                [
                    comic_id.clone().into(),
                    remote.library_id.clone().into(),
                    comic_path.into(),
                ],
            ))
            .await
            .unwrap();
            db.execute(Statement::from_sql_and_values(
                DatabaseBackend::Sqlite,
                "INSERT INTO comic_meta (comic_id, title, title_sort_key, content_rating, page_count)
                    VALUES (?, 'remote', 'remote', 'general', 4)",
                [comic_id.clone().into()],
            ))
            .await
            .unwrap();

            let summary = query_storage_accounting(Some(&remote.library_id), true)
                .await
                .unwrap();
            assert_eq!(summary.catalog_entry_count, 1);
            assert_eq!(summary.resource_count, 1);
            assert_eq!(summary.file_count, 1);
            assert_eq!(summary.image_page_count, 4);
            assert_eq!(summary.resource_total_size_known, 12000);

            let rows = query_inventory(Some(&remote.library_id), true).await.unwrap();
            assert_eq!(rows.len(), 1);
            assert_eq!(
                rows[0].location_key,
                hentai_core::sync::remote::normalize_remote_location_key(comic_path)
            );
        });
    });
}

#[test]
fn observed_size_preferred_over_catalog_for_accounting() {
    common::with_local_library(
        "inventory_observed.sqlite",
        &[("size.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                fake.insert_file(format!("{root}/size.cbz"), vec![b'x'; 10000]);
                check_library_resources_with(&library.library_id, Some(&fake))
                    .await
                    .unwrap();

                let summary = query_storage_accounting(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert_eq!(summary.resource_count, 1);
                assert!(summary.resource_total_size_known >= 10000);
            });
        },
    );
}
