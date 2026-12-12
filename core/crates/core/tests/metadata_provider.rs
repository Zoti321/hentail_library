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
    apply_comic_metadata_provider, comic_id_from_path, connection, find_comic_by_id,
    init_db_at_path, metadata_write_capability, parse_metadata_provider_envelope,
    refresh_comic_metadata, MetadataWriteCapability,
};
use sea_orm::{ConnectionTrait, DatabaseConnection, Statement};
use tempfile::TempDir;
use zip::write::SimpleFileOptions;
use zip::ZipWriter;

fn create_cbz(path: &Path, embedded_title: &str) {
    let file = File::create(path).expect("create cbz");
    let mut zip = ZipWriter::new(file);
    let options = SimpleFileOptions::default();
    let comic_info = format!(
        r#"<?xml version="1.0"?>
<ComicInfo>
  <Title>{embedded_title}</Title>
</ComicInfo>"#
    );
    zip.start_file("ComicInfo.xml", options).expect("comicinfo");
    zip.write_all(comic_info.as_bytes())
        .expect("write comicinfo");
    zip.start_file("01.jpg", options).expect("page");
    zip.write_all(b"fake-jpeg").expect("write page");
    zip.finish().expect("finish");
}

async fn upsert_path(db: &DatabaseConnection, path: &Path) {
    let parsed = parse_file(path).expect("parse").expect("resource");
    let comic = parsed_to_comic(&parsed);
    let items = vec![ScanItem::from_resource(comic)];
    let plan = build_scan_replace_plan(db, items, "").await.expect("plan");
    apply_scan_replace_plan(db, &plan, "")
        .await
        .expect("upsert");
}

#[test]
fn sidecar_comic_info_overlays_embedded_on_refresh_under_locks() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz(&cbz, "EmbeddedTitle");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='LockedTitle', title_locked=1, \
                     description='OldDesc', description_locked=0 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("seed locks");

            fs::write(
                temp.as_path().join("book.ComicInfo.xml"),
                r#"<?xml version="1.0"?>
<ComicInfo>
  <Title>SidecarTitle</Title>
  <Summary>FromSidecar</Summary>
</ComicInfo>"#,
            )
            .expect("sidecar");

            refresh_comic_metadata(&comic_id).await.expect("refresh");

            let comic = find_comic_by_id(&comic_id)
                .await
                .expect("find")
                .expect("exists");
            assert_eq!(comic.title, "LockedTitle");
            assert_eq!(comic.description.as_deref(), Some("FromSidecar"));
            assert!(comic.locks.title);
            assert!(!comic.locks.description);
        });
    });
}

#[test]
fn malformed_sidecar_fails_closed_without_changing_catalog_or_locks() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz(&cbz, "EmbeddedTitle");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='KeepMe', title_locked=1 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("seed");

            let sidecar = temp.as_path().join("book.ComicInfo.xml");
            let extension_xml = |raw: &str| format!(
                "<ComicInfo><Title>MustNotApply</Title><Summary>MustNotApply</Summary><hl:Metadata xmlns:hl=\"{}\"><![CDATA[{raw}]]></hl:Metadata></ComicInfo>",
                hentai_core::resource_metadata::EXTENSION_NAMESPACE
            );
            for payload in [
                "not-xml-at-all".to_owned(),
                extension_xml("invalid-json"),
                extension_xml(r#"{"version":9,"fields":{}}"#),
                extension_xml(r#"{"version":1,"fields":{"title":"Valid","tags":[3]}}"#),
            ] {
                fs::write(&sidecar, payload).expect("bad sidecar");

                let err = refresh_comic_metadata(&comic_id).await.expect_err("fail closed");
                assert!(
                    err.to_string().to_ascii_lowercase().contains("comicinfo")
                        || err.to_string().to_ascii_lowercase().contains("sidecar")
                        || err.to_string().to_ascii_lowercase().contains("metadata"),
                    "unexpected error: {err}"
                );

                let comic = find_comic_by_id(&comic_id)
                    .await
                    .expect("find")
                    .expect("exists");
                assert_eq!(comic.title, "KeepMe");
                assert_eq!(comic.description, None);
                assert_eq!(comic.tags, [] as [String; 0]);
                assert!(comic.locks.title);
            }
        });
    });
}

#[test]
fn user_import_envelope_merges_under_locks_without_network_hooks() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir").keep();
        let db_path = common::create_fixture_db(temp.as_path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");

            let cbz = temp.as_path().join("book.cbz");
            create_cbz(&cbz, "EmbeddedTitle");
            upsert_path(&db, &cbz).await;

            let comic_id = comic_id_from_path(&cbz.to_string_lossy());
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE comic_meta SET title='Locked', title_locked=1, \
                     description=NULL, description_locked=0 WHERE comic_id='{comic_id}'"
                ),
            ))
            .await
            .expect("seed");

            let envelope = br#"{"version":1,"fields":{"title":"ImportTitle","description":"ImportDesc","tags":["a"]}}"#;
            let snapshot = parse_metadata_provider_envelope(envelope).expect("parse");
            assert_eq!(snapshot.title, "ImportTitle");

            apply_comic_metadata_provider(&comic_id, &snapshot)
                .await
                .expect("apply");

            let comic = find_comic_by_id(&comic_id)
                .await
                .expect("find")
                .expect("exists");
            assert_eq!(comic.title, "Locked");
            assert_eq!(comic.description.as_deref(), Some("ImportDesc"));
            assert_eq!(comic.tags, vec!["a".to_owned()]);
            assert!(comic.locks.title);
            assert!(!comic.locks.description);
            assert!(!comic.locks.tags);
        });
    });
}

#[test]
fn malformed_import_envelope_fails_closed() {
    assert!(parse_metadata_provider_envelope(b"not-an-envelope").is_err());
    assert!(parse_metadata_provider_envelope(br#"{"version":2,"fields":{"title":"x"}}"#).is_err());
}

#[test]
fn write_capability_matrix_marks_rar_unsupported() {
    assert_eq!(
        metadata_write_capability("cbz"),
        MetadataWriteCapability::Supported
    );
    assert_eq!(
        metadata_write_capability("dir"),
        MetadataWriteCapability::Supported
    );
    assert_eq!(
        metadata_write_capability("epub"),
        MetadataWriteCapability::Supported
    );
    assert_eq!(
        metadata_write_capability("pdf"),
        MetadataWriteCapability::Supported
    );
    assert_eq!(
        metadata_write_capability("rar"),
        MetadataWriteCapability::Unsupported
    );
    assert_eq!(
        metadata_write_capability("cbr"),
        MetadataWriteCapability::Unsupported
    );
    assert_eq!(
        metadata_write_capability("unknown-format"),
        MetadataWriteCapability::Unsupported
    );
}
