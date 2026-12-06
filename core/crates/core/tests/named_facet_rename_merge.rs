#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::{
    add_named_facet_name, connection, count_named_facet_attachments, create_local_library,
    init_db_at_path, list_all_named_facet_names, merge_named_facet_name, rename_named_facet_name,
    replace_comic_named_facet, update_remote_library, JunctionNamedFacet,
};
use sea_orm::{ConnectionTrait, Statement};
use tempfile::TempDir;

async fn seed_comic(db: &impl ConnectionTrait, comic_id: &str, library_id: &str, path: &str) {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comics (comic_id, library_id, path, resource_type, resource_size, created_at, last_updated_at) \
         VALUES (?, ?, ?, 'cbz', 1, 1, 1)",
        [comic_id.into(), library_id.into(), path.into()],
    ))
    .await
    .unwrap();
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comic_meta (comic_id, title, content_rating, page_count) VALUES (?, ?, 'unknown', 1)",
        [comic_id.into(), comic_id.into()],
    ))
    .await
    .unwrap();
}

#[test]
fn rename_onto_existing_name_merges_without_duplicate_junctions() {
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.path().join("rename_merge.sqlite"))
                .await
                .unwrap();
            let root = temp.path().join("lib");
            std::fs::create_dir_all(&root).unwrap();
            let library = create_local_library(&root.to_string_lossy(), None)
                .await
                .unwrap();
            let db = connection().unwrap();
            seed_comic(&db, "c1", &library.library_id, "/c1.cbz").await;
            seed_comic(&db, "c2", &library.library_id, "/c2.cbz").await;
            add_named_facet_name(JunctionNamedFacet::Tag, "Source")
                .await
                .unwrap();
            add_named_facet_name(JunctionNamedFacet::Tag, "Target")
                .await
                .unwrap();
            replace_comic_named_facet(&db, JunctionNamedFacet::Tag, "c1", &["Source".into()])
                .await
                .unwrap();
            replace_comic_named_facet(
                &db,
                JunctionNamedFacet::Tag,
                "c2",
                &["Source".into(), "Target".into()],
            )
            .await
            .unwrap();

            rename_named_facet_name(JunctionNamedFacet::Tag, "Source", "Target")
                .await
                .unwrap();

            assert_eq!(
                list_all_named_facet_names(JunctionNamedFacet::Tag)
                    .await
                    .unwrap(),
                vec!["Target".to_string()]
            );
            assert_eq!(
                count_named_facet_attachments(JunctionNamedFacet::Tag, "Target")
                    .await
                    .unwrap(),
                2
            );
            let c2 = db
                .query_all(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    "SELECT tag_name FROM comic_tags WHERE comic_id = 'c2' ORDER BY tag_name"
                        .to_string(),
                ))
                .await
                .unwrap();
            assert_eq!(c2.len(), 1);
        });
    });
}

#[test]
fn merge_named_facet_still_rejects_missing_or_same() {
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.path().join("merge_err.sqlite"))
                .await
                .unwrap();
            add_named_facet_name(JunctionNamedFacet::Parody, "Only")
                .await
                .unwrap();
            assert!(
                merge_named_facet_name(JunctionNamedFacet::Parody, "Missing", "Only")
                    .await
                    .is_err()
            );
            assert!(
                merge_named_facet_name(JunctionNamedFacet::Parody, "Only", "Only")
                    .await
                    .is_err()
            );
        });
    });
}

#[test]
fn unreachable_remote_root_update_saves_without_requiring_migration() {
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.path().join("remote_root.sqlite"))
                .await
                .unwrap();
            let library =
                hentai_core::create_remote_library("https://127.0.0.1:9/dav/old", "u", false, None)
                    .await
                    .unwrap();
            let updated = update_remote_library(
                &library.library_id,
                "https://127.0.0.1:9/dav/new",
                "u",
                false,
            )
            .await
            .unwrap();
            assert!(updated.root_path.contains("/dav/new"));
        });
    });
}
