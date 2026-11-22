#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Browse `query` must filter the catalog: short CJK tags hit via substring;
//! non-matching keywords must yield **0** rows (never the unfiltered total).

mod common;

use hentai_core::ComicGrouping;
use hentai_core::{
    connection, create_local_library, fetch_comics_browse_page, fetch_comics_page, init_db_at_path,
    update_comic_user_meta, ComicFilterDto, ComicSortFieldDto, ComicSortOptionDto, PageRequestDto,
    UpdateComicUserMetaDto,
};
use sea_orm::{ConnectionTrait, DatabaseConnection, Statement, Value};
use tempfile::TempDir;

fn text(s: &str) -> Value {
    Value::String(Some(Box::new(s.to_string())))
}

async fn exec(db: &DatabaseConnection, sql: &str, values: Vec<Value>) {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        sql,
        values,
    ))
    .await
    .expect(sql);
}

async fn clear_library(db: &DatabaseConnection) {
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "DELETE FROM series_items; DELETE FROM series; DELETE FROM comic_tags; \
         DELETE FROM comic_authors; DELETE FROM comic_parodies; DELETE FROM comic_characters; \
         DELETE FROM comic_search_doc; DELETE FROM comic_meta; DELETE FROM comics"
            .to_string(),
    ))
    .await
    .expect("clear");
}

async fn insert_comic(db: &DatabaseConnection, comic_id: &str, title: &str) {
    exec(
        db,
        "INSERT INTO comics (comic_id, path, resource_type, resource_size, created_at, last_updated_at) \
         VALUES (?, ?, 'cbz', 1, 1, 1)",
        vec![
            text(comic_id),
            text(&format!("E:/lib/{comic_id}.cbz")),
        ],
    )
    .await;
    exec(
        db,
        "INSERT INTO comic_meta (comic_id, title, title_sort_key, content_rating, page_count) \
         VALUES (?, ?, ?, 'unknown', 1)",
        vec![text(comic_id), text(title), text(title)],
    )
    .await;
}

async fn stamp_all_to_library(db: &DatabaseConnection) -> String {
    let lib = create_local_library("E:/lib", None)
        .await
        .expect("create library");
    exec(
        db,
        "UPDATE comics SET library_id = ?",
        vec![text(&lib.library_id)],
    )
    .await;
    lib.library_id
}

async fn fetch_total(filter: ComicFilterDto) -> i64 {
    let page = fetch_comics_page(
        PageRequestDto {
            page: 1,
            page_size: 50,
        },
        filter,
        ComicGrouping::None,
        ComicSortOptionDto {
            field: ComicSortFieldDto::Title,
            descending: false,
        },
    )
    .await
    .expect("page");
    page.total_count
}

fn run<F: std::future::Future<Output = ()>>(body: impl FnOnce(DatabaseConnection) -> F) {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            clear_library(&db).await;
            body(db).await;
        });
    });
}

#[test]
fn short_cjk_tag_query_filters_and_miss_is_empty_not_full_catalog() {
    run(|db| async move {
        insert_comic(&db, "c-tagged", "plain title").await;
        insert_comic(&db, "c-other", "other title").await;
        let library_id = stamp_all_to_library(&db).await;

        update_comic_user_meta(
            "c-tagged",
            UpdateComicUserMetaDto {
                tags: Some(vec!["群交".to_string()]),
                ..Default::default()
            },
        )
        .await
        .expect("tag");

        let unfiltered = fetch_total(ComicFilterDto {
            library_id: Some(library_id.clone()),
            ..Default::default()
        })
        .await;
        assert_eq!(unfiltered, 2, "fixture size");

        let tag_hits = fetch_total(ComicFilterDto {
            library_id: Some(library_id.clone()),
            query: Some("群交".to_string()),
            ..Default::default()
        })
        .await;
        assert_eq!(tag_hits, 1, "2-char tag must match via substring fallback");

        let miss = fetch_total(ComicFilterDto {
            library_id: Some(library_id.clone()),
            query: Some("zzznomatchxyz999".to_string()),
            ..Default::default()
        })
        .await;
        assert_eq!(
            miss, 0,
            "non-matching query must be empty, not full catalog ({unfiltered})"
        );

        // Browse page runs dictionary suggestions on zero hits; that path must
        // not Err (previously used tags.tag_name — column is tags.name).
        let browse = fetch_comics_browse_page(
            PageRequestDto {
                page: 1,
                page_size: 48,
            },
            ComicFilterDto {
                library_id: Some(library_id),
                query: Some("11111111111".to_string()),
                ..Default::default()
            },
            ComicGrouping::None,
            ComicSortOptionDto {
                field: ComicSortFieldDto::Title,
                descending: false,
            },
        )
        .await
        .expect("zero-hit browse must succeed even when suggestions run");
        assert_eq!(browse.total_count, 0);
        assert!(browse.items.is_empty());
    });
}
