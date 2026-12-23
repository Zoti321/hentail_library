#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::fs::{self, File};
use std::io::Write;
use std::path::Path;

use hentai_core::resource::{parse_file, parsed_to_comic};
use hentai_core::sync::plan::build_scan_replace_plan;
use hentai_core::sync::scanner::ScanItem;
use hentai_core::sync::writer::apply_scan_replace_plan;
use hentai_core::{
    cancel_sync, comic_id_from_path, connection, create_local_library, create_remote_library,
    create_sync_handle, find_comic_by_id, find_series_by_id, init_db_at_path,
    refresh_comic_metadata, refresh_library_metadata, refresh_series_metadata,
    series_id_from_folder_path, try_acquire_library_write_lock, HentaiErrorCode,
};
use sea_orm::{ConnectionTrait, DatabaseConnection, Statement};
use tempfile::TempDir;
use zip::write::SimpleFileOptions;
use zip::ZipWriter;

/// The title the CBZ fixtures carry; the atomicity test's trigger fires on it.
const COMIC_INFO_TITLE: &str = "FreshRefresh";

fn create_cbz_with_title(path: &Path, title: &str) {
    let file = File::create(path).expect("create cbz");
    let mut zip = ZipWriter::new(file);
    let options = SimpleFileOptions::default();
    let comic_info = format!(
        r#"<?xml version="1.0"?>
<ComicInfo>
  <Title>{title}</Title>
</ComicInfo>"#
    );
    zip.start_file("ComicInfo.xml", options).expect("comicinfo");
    zip.write_all(comic_info.as_bytes())
        .expect("write comicinfo");
    zip.start_file("01.jpg", options).expect("page");
    zip.write_all(b"fake-jpeg").expect("write page");
    zip.finish().expect("finish");
}

async fn upsert_paths(db: &DatabaseConnection, paths: &[&Path]) {
    let mut items = Vec::new();
    for path in paths {
        let parsed = parse_file(path).expect("parse").expect("resource");
        let comic = parsed_to_comic(&parsed);
        items.push(ScanItem::from_resource(comic));
    }
    let plan = build_scan_replace_plan(db, items, "").await.expect("plan");
    apply_scan_replace_plan(db, &plan, "")
        .await
        .expect("upsert");
}

async fn upsert_path(db: &DatabaseConnection, path: &Path) {
    upsert_paths(db, &[path]).await;
}

async fn seed_failing_comic_meta_trigger(db: &DatabaseConnection) {
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "CREATE TRIGGER block_refresh_meta_upsert BEFORE UPDATE ON comic_meta \
             WHEN NEW.title = '{COMIC_INFO_TITLE}' \
             BEGIN SELECT RAISE(ABORT, 'title upsert blocked'); END"
        ),
    ))
    .await
    .expect("seed trigger");
}

async fn drop_failing_comic_meta_trigger(db: &DatabaseConnection) {
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "DROP TRIGGER IF EXISTS block_refresh_meta_upsert".to_string(),
    ))
    .await
    .expect("drop trigger");
}

#[test]
fn series_refresh_and_rebuild_preserve_unlocked_editorial_fields() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let db_path = common::create_fixture_db(&root);
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(&db_path).await.unwrap();
            let db = connection().unwrap();
            let folder = root.join("FolderSeries");
            fs::create_dir(&folder).unwrap();
            let cbz = folder.join("book.cbz");
            create_cbz_with_title(&cbz, "Embedded title");
            fs::write(
                folder.join("book.ComicInfo.xml"),
                "<ComicInfo><Title>Sidecar title</Title><Series>Other series</Series>\
                 <Count>99</Count><Status>Ended</Status></ComicInfo>",
            )
            .unwrap();
            upsert_path(&db, &cbz).await;
            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            for locked in [false, true] {
                db.execute(Statement::from_sql_and_values(
                    sea_orm::DatabaseBackend::Sqlite,
                    "UPDATE series SET name='Custom', name_locked=0, \
                     serialization_status='ongoing', total_count=7, \
                     serialization_status_locked=?, total_count_locked=? WHERE series_id=?",
                    [locked.into(), locked.into(), series_id.clone().into()],
                ))
                .await
                .unwrap();
                let result = refresh_series_metadata(&series_id, &create_sync_handle(), |_| {})
                    .await
                    .unwrap();
                assert_eq!((result.succeeded, result.failed), (1, 0));
                assert_eq!(
                    find_comic_by_id(&comic_id_from_path(&cbz.to_string_lossy()))
                        .await
                        .unwrap()
                        .unwrap()
                        .title,
                    "Sidecar title"
                );
                hentai_core::sync::series_rebuild::rebuild_series_from_comics(&db, None)
                    .await
                    .unwrap();
                let series = find_series_by_id(&series_id).await.unwrap().unwrap();
                assert_eq!(series.name, "FolderSeries");
                assert_eq!(series.serialization_status, "ongoing");
                assert_eq!(series.total_count, Some(7));
                assert_eq!(series.locks.serialization_status, locked);
                assert_eq!(series.locks.total_count, locked);
            }
        });
    });
}

#[test]
fn refresh_comic_metadata_overwrites_unlocked_title_from_disk() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz_with_title(&cbz, "FromDisk");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldTitle', title_locked=0 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("set old title");

            refresh_comic_metadata(&comic_id)
                .await
                .expect("refresh");

            let comic = find_comic_by_id(&comic_id)
                .await
                .expect("find")
                .expect("exists");
            assert_eq!(comic.title, "FromDisk");
        });
    });
}

#[test]
fn refresh_comic_metadata_preserves_locked_title() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz_with_title(&cbz, "FromDisk");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='LockedTitle', title_locked=1 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("lock title");

            refresh_comic_metadata(&comic_id)
                .await
                .expect("refresh");

            let comic = find_comic_by_id(&comic_id)
                .await
                .expect("find")
                .expect("exists");
            assert_eq!(comic.title, "LockedTitle");
            assert!(comic.locks.title);
        });
    });
}

#[test]
fn refresh_comic_metadata_fails_when_file_missing_without_changing_db() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz_with_title(&cbz, "FromDisk");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldTitle', title_locked=0 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("set old title");
            fs::remove_file(&cbz).expect("remove file");

            let err = refresh_comic_metadata(&comic_id)
                .await
                .expect_err("missing file");
            assert_eq!(err.code, HentaiErrorCode::ReaderNotFound);

            let comic = find_comic_by_id(&comic_id)
                .await
                .expect("find")
                .expect("exists");
            assert_eq!(comic.title, "OldTitle");
        });
    });
}

#[test]
fn refresh_comic_metadata_is_atomic_per_comic() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz_with_title(&cbz, "FreshRefresh");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldTitle', title_locked=0 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("set old title");

            // Fail the comic_meta upsert of this refresh, after its comics row
            // has been written. Without a transaction the comics row stays
            // updated and the refresh result is torn.
            seed_failing_comic_meta_trigger(&db).await;

            let err = refresh_comic_metadata(&comic_id)
                .await
                .expect_err("trigger aborts the write");
            assert!(
                err.message.contains("title upsert blocked"),
                "unexpected error: {err:?}"
            );

            drop_failing_comic_meta_trigger(&db).await;

            let comic = find_comic_by_id(&comic_id)
                .await
                .expect("find")
                .expect("exists");
            assert_eq!(comic.title, "OldTitle");

            let rows = db
                .query_all(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!("SELECT title FROM comic_meta WHERE comic_id='{comic_id}'"),
                ))
                .await
                .expect("query");
            assert_eq!(rows.len(), 1);
            assert_eq!(
                rows[0].try_get::<String>("", "title").expect("title"),
                "OldTitle"
            );
        });
    });
}

#[test]
fn refresh_comic_metadata_rejects_when_library_write_lock_held() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz_with_title(&cbz, "FromDisk");
            upsert_path(&db, &cbz).await;
            let comic_id = comic_id_from_path(&cbz.to_string_lossy());

            let _guard = try_acquire_library_write_lock().expect("hold lock");
            let err = refresh_comic_metadata(&comic_id).await.expect_err("busy");
            assert_eq!(err.code, HentaiErrorCode::Validation);
        });
    });
}

#[test]
fn refresh_series_metadata_refreshes_members_and_unlocked_name() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let folder = temp.as_path().join("FolderSeries");
            fs::create_dir_all(&folder).expect("mkdir");
            let a = folder.join("a.cbz");
            let b = folder.join("b.cbz");
            create_cbz_with_title(&a, "DiskA");
            create_cbz_with_title(&b, "DiskB");
            upsert_paths(&db, &[&a, &b]).await;

            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            let id_a = comic_id_from_path(&a.to_string_lossy());
            let id_b = comic_id_from_path(&b.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldA', title_locked=0 WHERE comic_id='{id_a}'"
                ),
            ))
            .await
            .expect("seed a");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldB', title_locked=0 WHERE comic_id='{id_b}'"
                ),
            ))
            .await
            .expect("seed b");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE series SET name='CustomName', name_locked=0 WHERE series_id='{series_id}'"
                ),
            ))
            .await
            .expect("seed series name");

            let mut progress = Vec::new();
            let handle = create_sync_handle();
            let result = refresh_series_metadata(&series_id, &handle, |p| progress.push(p))
                .await
                .expect("refresh series");

            assert_eq!(result.succeeded, 2);
            assert_eq!(result.failed, 0);
            assert!(!result.cancelled);
            assert!(progress.iter().any(|p| p.total == 2 && p.current == 2));
            assert_eq!(
                find_comic_by_id(&id_a).await.expect("a").expect("exists").title,
                "DiskA"
            );
            assert_eq!(
                find_comic_by_id(&id_b).await.expect("b").expect("exists").title,
                "DiskB"
            );
            let series = find_series_by_id(&series_id)
                .await
                .expect("series")
                .expect("exists");
            assert_eq!(series.name, "FolderSeries");
        });
    });
}

#[test]
fn refresh_series_metadata_preserves_locked_name_and_continues_after_member_failure() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let folder = temp.as_path().join("LockedNameSeries");
            fs::create_dir_all(&folder).expect("mkdir");
            let a = folder.join("a.cbz");
            let b = folder.join("b.cbz");
            create_cbz_with_title(&a, "DiskA");
            create_cbz_with_title(&b, "DiskB");
            upsert_paths(&db, &[&a, &b]).await;

            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            let id_a = comic_id_from_path(&a.to_string_lossy());
            let id_b = comic_id_from_path(&b.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldA', title_locked=0 WHERE comic_id='{id_a}'"
                ),
            ))
            .await
            .expect("seed a");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldB', title_locked=0 WHERE comic_id='{id_b}'"
                ),
            ))
            .await
            .expect("seed b");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE series SET name='KeepMe', name_locked=1 WHERE series_id='{series_id}'"
                ),
            ))
            .await
            .expect("seed series name");
            fs::remove_file(&a).expect("remove a");

            let handle = create_sync_handle();
            let result = refresh_series_metadata(&series_id, &handle, |_| {})
                .await
                .expect("refresh series");

            assert_eq!(result.succeeded, 1);
            assert_eq!(result.failed, 1);
            assert!(!result.cancelled);
            assert_eq!(
                find_comic_by_id(&id_a)
                    .await
                    .expect("a")
                    .expect("exists")
                    .title,
                "OldA"
            );
            assert_eq!(
                find_comic_by_id(&id_b)
                    .await
                    .expect("b")
                    .expect("exists")
                    .title,
                "DiskB"
            );
            let series = find_series_by_id(&series_id)
                .await
                .expect("series")
                .expect("exists");
            assert_eq!(series.name, "KeepMe");
            assert!(series.locks.name);
        });
    });
}

#[test]
fn refresh_series_metadata_rejects_when_library_write_lock_held() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let _guard = try_acquire_library_write_lock().expect("hold lock");
            let handle = create_sync_handle();
            let err = refresh_series_metadata("missing", &handle, |_| {})
                .await
                .expect_err("busy");
            assert_eq!(err.code, HentaiErrorCode::Validation);
        });
    });
}

#[test]
fn refresh_library_metadata_refreshes_comics_and_unlocked_series_name() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let root = temp.as_path().join("lib_root");
        fs::create_dir_all(&root).expect("mkdir root");
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            let library = create_local_library(root.to_string_lossy().as_ref(), Some("Lib"))
                .await
                .expect("create library");
            let library_id = library.library_id.clone();

            let folder = root.join("FolderSeries");
            fs::create_dir_all(&folder).expect("mkdir");
            let a = folder.join("a.cbz");
            let b = folder.join("b.cbz");
            create_cbz_with_title(&a, "DiskA");
            create_cbz_with_title(&b, "DiskB");
            upsert_paths(&db, &[&a, &b]).await;

            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            let id_a = comic_id_from_path(&a.to_string_lossy());
            let id_b = comic_id_from_path(&b.to_string_lossy());
            for id in [&id_a, &id_b] {
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!("UPDATE comics SET library_id='{library_id}' WHERE comic_id='{id}'"),
                ))
                .await
                .expect("assign comic library");
            }
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE series SET library_id='{library_id}', name='CustomName', name_locked=0 WHERE series_id='{series_id}'"
                ),
            ))
            .await
            .expect("assign series");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldA', title_locked=0 WHERE comic_id='{id_a}'"
                ),
            ))
            .await
            .expect("seed a");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='OldB', title_locked=0 WHERE comic_id='{id_b}'"
                ),
            ))
            .await
            .expect("seed b");

            let handle = create_sync_handle();
            let result = refresh_library_metadata(&library_id, &handle, |_| {})
                .await
                .expect("refresh library");

            assert_eq!(result.succeeded, 2);
            assert_eq!(result.failed, 0);
            assert!(!result.cancelled);
            assert!(!result.skipped);
            assert_eq!(
                find_comic_by_id(&id_a).await.expect("a").expect("exists").title,
                "DiskA"
            );
            assert_eq!(
                find_series_by_id(&series_id)
                    .await
                    .expect("series")
                    .expect("exists")
                    .name,
                "FolderSeries"
            );
        });
    });
}

#[test]
fn refresh_library_metadata_stops_on_cancel_and_keeps_partial_writes() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let root = temp.as_path().join("lib_cancel");
        fs::create_dir_all(&root).expect("mkdir root");
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            let library = create_local_library(root.to_string_lossy().as_ref(), Some("Lib"))
                .await
                .expect("create library");
            let library_id = library.library_id.clone();

            let a = root.join("a.cbz");
            let b = root.join("b.cbz");
            create_cbz_with_title(&a, "DiskA");
            create_cbz_with_title(&b, "DiskB");
            upsert_paths(&db, &[&a, &b]).await;
            let id_a = comic_id_from_path(&a.to_string_lossy());
            let id_b = comic_id_from_path(&b.to_string_lossy());
            for id in [&id_a, &id_b] {
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!("UPDATE comics SET library_id='{library_id}' WHERE comic_id='{id}'"),
                ))
                .await
                .expect("assign");
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!(
                        "UPDATE comic_meta SET title='Old', title_locked=0 WHERE comic_id='{id}'"
                    ),
                ))
                .await
                .expect("seed");
            }

            let handle = create_sync_handle();
            let cancel_handle = handle.clone();
            let result = refresh_library_metadata(&library_id, &handle, |_| {
                cancel_sync(&cancel_handle);
            })
            .await
            .expect("refresh library");

            assert!(result.cancelled);
            assert_eq!(result.succeeded + result.failed, 1);
            let titles = [
                find_comic_by_id(&id_a)
                    .await
                    .expect("a")
                    .expect("exists")
                    .title,
                find_comic_by_id(&id_b)
                    .await
                    .expect("b")
                    .expect("exists")
                    .title,
            ];
            assert!(
                titles.iter().filter(|t| t.as_str() == "Old").count() == 1,
                "exactly one comic should remain unrefreshed, got {titles:?}"
            );
        });
    });
}

#[test]
fn refresh_library_metadata_scopes_to_target_library_only() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let root_a = temp.as_path().join("lib_a");
        let root_b = temp.as_path().join("lib_b");
        fs::create_dir_all(&root_a).expect("mkdir a");
        fs::create_dir_all(&root_b).expect("mkdir b");
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            let lib_a = create_local_library(root_a.to_string_lossy().as_ref(), Some("A"))
                .await
                .expect("lib a");
            let lib_b = create_local_library(root_b.to_string_lossy().as_ref(), Some("B"))
                .await
                .expect("lib b");

            let path_a = root_a.join("a.cbz");
            let path_b = root_b.join("b.cbz");
            create_cbz_with_title(&path_a, "DiskA");
            create_cbz_with_title(&path_b, "DiskB");
            upsert_paths(&db, &[&path_a, &path_b]).await;
            let id_a = comic_id_from_path(&path_a.to_string_lossy());
            let id_b = comic_id_from_path(&path_b.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comics SET library_id='{}' WHERE comic_id='{id_a}'",
                    lib_a.library_id
                ),
            ))
            .await
            .expect("assign a");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comics SET library_id='{}' WHERE comic_id='{id_b}'",
                    lib_b.library_id
                ),
            ))
            .await
            .expect("assign b");
            for (id, title) in [(&id_a, "OldA"), (&id_b, "OldB")] {
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!(
                        "UPDATE comic_meta SET title='{title}', title_locked=0 WHERE comic_id='{id}'"
                    ),
                ))
                .await
                .expect("seed");
            }

            let handle = create_sync_handle();
            let result = refresh_library_metadata(&lib_a.library_id, &handle, |_| {})
                .await
                .expect("refresh a");
            assert_eq!(result.succeeded, 1);
            assert_eq!(
                find_comic_by_id(&id_a).await.expect("a").expect("exists").title,
                "DiskA"
            );
            assert_eq!(
                find_comic_by_id(&id_b).await.expect("b").expect("exists").title,
                "OldB"
            );
        });
    });
}

#[test]
fn refresh_library_metadata_skips_remote_without_credentials() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let library = create_remote_library("https://nas.example/dav", "u", false, None)
                .await
                .expect("remote library");
            let handle = create_sync_handle();
            let result = refresh_library_metadata(&library.library_id, &handle, |_| {})
                .await
                .expect("skip");
            assert!(result.skipped);
            assert_eq!(result.succeeded, 0);
            assert_eq!(result.failed, 0);
            assert!(!result.cancelled);
            let message = result.skip_message.expect("skip message");
            assert!(message.contains("缺少凭证"), "{message}");
        });
    });
}

#[test]
fn refresh_library_metadata_rejects_when_library_write_lock_held() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let _guard = try_acquire_library_write_lock().expect("hold lock");
            let handle = create_sync_handle();
            let err = refresh_library_metadata("missing", &handle, |_| {})
                .await
                .expect_err("busy");
            assert_eq!(err.code, HentaiErrorCode::Validation);
        });
    });
}

#[test]
fn refresh_library_metadata_continues_after_comic_failure() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let root = temp.as_path().join("lib_partial");
        fs::create_dir_all(&root).expect("mkdir root");
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            let library = create_local_library(root.to_string_lossy().as_ref(), Some("Lib"))
                .await
                .expect("create library");
            let library_id = library.library_id.clone();

            let a = root.join("a.cbz");
            let b = root.join("b.cbz");
            create_cbz_with_title(&a, "DiskA");
            create_cbz_with_title(&b, "DiskB");
            upsert_paths(&db, &[&a, &b]).await;
            let id_a = comic_id_from_path(&a.to_string_lossy());
            let id_b = comic_id_from_path(&b.to_string_lossy());
            for id in [&id_a, &id_b] {
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!("UPDATE comics SET library_id='{library_id}' WHERE comic_id='{id}'"),
                ))
                .await
                .expect("assign");
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!(
                        "UPDATE comic_meta SET title='Old', title_locked=0 WHERE comic_id='{id}'"
                    ),
                ))
                .await
                .expect("seed");
            }
            fs::remove_file(&a).expect("remove a");

            let handle = create_sync_handle();
            let result = refresh_library_metadata(&library_id, &handle, |_| {})
                .await
                .expect("refresh library");
            assert_eq!(result.succeeded, 1);
            assert_eq!(result.failed, 1);
            assert!(!result.cancelled);
            assert_eq!(
                find_comic_by_id(&id_a)
                    .await
                    .expect("a")
                    .expect("exists")
                    .title,
                "Old"
            );
            assert_eq!(
                find_comic_by_id(&id_b)
                    .await
                    .expect("b")
                    .expect("exists")
                    .title,
                "DiskB"
            );
        });
    });
}

#[test]
fn refresh_series_metadata_stops_on_cancel_and_keeps_partial_writes() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let folder = temp.as_path().join("CancelSeries");
            fs::create_dir_all(&folder).expect("mkdir");
            let a = folder.join("a.cbz");
            let b = folder.join("b.cbz");
            create_cbz_with_title(&a, "DiskA");
            create_cbz_with_title(&b, "DiskB");
            upsert_paths(&db, &[&a, &b]).await;
            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            let id_a = comic_id_from_path(&a.to_string_lossy());
            let id_b = comic_id_from_path(&b.to_string_lossy());
            for id in [&id_a, &id_b] {
                db.execute(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!(
                        "UPDATE comic_meta SET title='Old', title_locked=0 WHERE comic_id='{id}'"
                    ),
                ))
                .await
                .expect("seed");
            }
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE series SET name='CustomName', name_locked=0 WHERE series_id='{series_id}'"
                ),
            ))
            .await
            .expect("seed series name");

            let handle = create_sync_handle();
            let cancel_handle = handle.clone();
            let result = refresh_series_metadata(&series_id, &handle, |_| {
                cancel_sync(&cancel_handle);
            })
            .await
            .expect("refresh series");

            assert!(result.cancelled);
            assert_eq!(result.succeeded + result.failed, 1);
            let series = find_series_by_id(&series_id)
                .await
                .expect("series")
                .expect("exists");
            assert_eq!(series.name, "CustomName");
        });
    });
}

fn series_name_edit_during_refresh(locks: (bool, bool)) {
    let (initial_locked, lock_during_refresh) = locks;
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let db_path = common::create_fixture_db(&root);
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(&db_path).await.unwrap();
            let db = connection().unwrap();
            let folder = root.join("FolderSeries");
            fs::create_dir(&folder).unwrap();
            let cbz = folder.join("book.cbz");
            create_cbz_with_title(&cbz, "Disk title");
            upsert_path(&db, &cbz).await;
            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE series SET name = 'Opening name', name_locked = ? WHERE series_id = ?",
                [initial_locked.into(), series_id.clone().into()],
            )).await.unwrap();
            let notifications = hentai_core::revision::notify_count();
            let mut changed = false;
            let result = refresh_series_metadata(&series_id, &create_sync_handle(), |_| {
                let conn = rusqlite::Connection::open(&db_path).unwrap();
                conn.execute(
                    "UPDATE series SET name = 'Newest user name', name_locked = ?, total_count = 8, total_count_locked = 1 WHERE series_id = ?",
                    rusqlite::params![lock_during_refresh, &series_id],
                ).unwrap();
                changed = true;
            }).await.unwrap();
            assert!(changed);
            assert_eq!(result.succeeded, 1);
            assert_eq!(result.failed, 0);
            let series = find_series_by_id(&series_id).await.unwrap().unwrap();
            assert_eq!(series.name, if lock_during_refresh { "Newest user name" } else { "FolderSeries" });
            assert_eq!(series.locks.name, lock_during_refresh);
            assert_eq!(series.total_count, Some(8));
            assert!(series.locks.total_count);
            let expected_notifications = if lock_during_refresh { 1 } else { 2 };
            assert_eq!(hentai_core::revision::notify_count(), notifications + expected_notifications);
        });
    });
}

#[test]
fn refresh_series_name_preserves_a_name_locked_after_member_refresh() {
    series_name_edit_during_refresh((false, true));
}

#[test]
fn refresh_series_name_uses_a_lock_released_after_member_refresh() {
    series_name_edit_during_refresh((true, false));
}

#[test]
fn refresh_series_name_without_members_notifies_only_after_a_change() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let db_path = common::create_fixture_db(&root);
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(&db_path).await.unwrap();
            let db = connection().unwrap();
            let folder = root.join("FolderSeries");
            fs::create_dir(&folder).unwrap();
            let cbz = folder.join("book.cbz");
            create_cbz_with_title(&cbz, "Disk title");
            upsert_path(&db, &cbz).await;
            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "DELETE FROM series_items WHERE series_id = ?",
                [series_id.clone().into()],
            ))
            .await
            .unwrap();
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE series SET name = 'Opening name', name_locked = 0 WHERE series_id = ?",
                [series_id.clone().into()],
            ))
            .await
            .unwrap();
            let notifications = hentai_core::revision::notify_count();
            for _ in 0..2 {
                let result = refresh_series_metadata(&series_id, &create_sync_handle(), |_| {})
                    .await
                    .unwrap();
                assert_eq!(result.succeeded, 0);
                assert_eq!(result.failed, 0);
                assert_eq!(
                    find_series_by_id(&series_id).await.unwrap().unwrap().name,
                    "FolderSeries"
                );
                assert_eq!(hentai_core::revision::notify_count(), notifications + 1);
            }
        });
    });
}

#[test]
fn series_and_library_refresh_exclude_comics_already_in_trash() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let db_path = common::create_fixture_db(&root);
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(&db_path).await.unwrap();
            let db = connection().unwrap();
            let library = create_local_library(&root.to_string_lossy(), None)
                .await
                .unwrap();
            let folder = root.join("FolderSeries");
            fs::create_dir(&folder).unwrap();
            let active = folder.join("active.cbz");
            let trash = folder.join("trash.cbz");
            create_cbz_with_title(&active, "Active title");
            create_cbz_with_title(&trash, "Trash title");
            upsert_paths(&db, &[&active, &trash]).await;
            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            let trash_id = comic_id_from_path(&trash.to_string_lossy());
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE comics SET library_id = ?",
                [library.library_id.clone().into()],
            ))
            .await
            .unwrap();
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE series SET library_id = ? WHERE series_id = ?",
                [library.library_id.clone().into(), series_id.clone().into()],
            ))
            .await
            .unwrap();
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE comics SET deleted_at = 20 WHERE comic_id = ?",
                [trash_id.clone().into()],
            ))
            .await
            .unwrap();
            // A trashed resource must not be opened or reported as a refresh failure.
            fs::remove_file(&trash).unwrap();
            let mut progress = Vec::new();
            let series_result =
                refresh_series_metadata(&series_id, &create_sync_handle(), |p| progress.push(p))
                    .await
                    .unwrap();
            assert_eq!((series_result.succeeded, series_result.failed), (1, 0));
            assert!(progress.iter().all(|p| p.total == 1));
            progress.clear();
            let library_result =
                refresh_library_metadata(&library.library_id, &create_sync_handle(), |p| {
                    progress.push(p);
                })
                .await
                .unwrap();
            assert_eq!((library_result.succeeded, library_result.failed), (1, 0));
            assert!(progress.iter().all(|p| p.total == 1));
            assert_eq!(
                find_comic_by_id(&trash_id).await.unwrap().unwrap().title,
                "Trash title"
            );
        });
    });
}

fn cancel_before_series_name_update(without_members: bool) {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let db_path = common::create_fixture_db(&root);
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(&db_path).await.unwrap();
            let db = connection().unwrap();
            let library = create_local_library(&root.to_string_lossy(), None).await.unwrap();
            let folder = root.join("FolderSeries");
            fs::create_dir(&folder).unwrap();
            let cbz = folder.join("book.cbz");
            create_cbz_with_title(&cbz, "Disk title");
            upsert_path(&db, &cbz).await;
            let series_id = series_id_from_folder_path(&folder.to_string_lossy());
            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE comics SET library_id = ? WHERE comic_id = ?",
                [library.library_id.clone().into(), comic_id.clone().into()],
            )).await.unwrap();
            db.execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "UPDATE series SET name = 'Opening name', name_locked = 0, library_id = ? WHERE series_id = ?",
                [library.library_id.clone().into(), series_id.clone().into()],
            )).await.unwrap();
            if without_members {
                db.execute(Statement::from_sql_and_values(
                    sea_orm::DatabaseBackend::Sqlite,
                    "DELETE FROM comics WHERE comic_id = ?",
                    [comic_id.into()],
                )).await.unwrap();
            }
            for library_scope in [false, true] {
                let handle = create_sync_handle();
                if without_members { cancel_sync(&handle); }
                let notifications = hentai_core::revision::notify_count();
                let emit = |_| cancel_sync(&handle);
                let (succeeded, failed, cancelled) = if library_scope {
                    let result = refresh_library_metadata(&library.library_id, &handle, emit).await.unwrap();
                    (result.succeeded, result.failed, result.cancelled)
                } else {
                    let result = refresh_series_metadata(&series_id, &handle, emit).await.unwrap();
                    (result.succeeded, result.failed, result.cancelled)
                };
                assert!(cancelled, "scope library={library_scope}");
                let committed_members = i32::from(!without_members);
                assert_eq!((succeeded, failed), (committed_members, 0));
                assert_eq!(find_series_by_id(&series_id).await.unwrap().unwrap().name, "Opening name");
                assert_eq!(
                    hentai_core::revision::notify_count(),
                    notifications + hentai_core::util::i32_to_u64(committed_members)
                );
            }
        });
    });
}

#[test]
fn series_and_library_refresh_cancel_after_the_last_member_without_renaming() {
    cancel_before_series_name_update(false);
}

#[test]
fn series_and_library_refresh_cancel_without_members_before_renaming() {
    cancel_before_series_name_update(true);
}
