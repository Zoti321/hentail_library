#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Browse `query` must filter the catalog: short CJK tags hit via substring;
//! non-matching keywords must yield **0** rows (never the unfiltered total).
//! Series browse shares fail-closed + best-effort suggest contracts with Comic.

mod common;

use hentai_core::search::{suggest_comic_browse_relaxations, upsert_series_search_doc};
use hentai_core::ComicGrouping;
use hentai_core::{
    connection, create_local_library, fetch_comics_browse_page, fetch_comics_page,
    fetch_series_browse_page, init_db_at_path, update_comic_user_meta, ComicFilterDto,
    ComicSortFieldDto, ComicSortOptionDto, PageRequestDto, SeriesFilterDto, SeriesGrouping,
    SeriesSortFieldDto, SeriesSortOptionDto, UpdateComicUserMetaDto,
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
        "DELETE FROM series_items; DELETE FROM series_search_doc; DELETE FROM series; \
         DELETE FROM comic_tags; DELETE FROM comic_authors; DELETE FROM comic_parodies; \
         DELETE FROM comic_characters; DELETE FROM comic_search_doc; DELETE FROM comic_meta; \
         DELETE FROM comics"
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

#[test]
fn series_zero_hit_browse_succeeds_and_fail_closed() {
    run(|db| async move {
        insert_comic(&db, "c-s1", "member").await;
        let library_id = stamp_all_to_library(&db).await;
        exec(
            &db,
            "INSERT INTO series (series_id, folder_path, name, name_sort_key, \
             serialization_status, total_count, library_id) \
             VALUES (?, ?, ?, ?, 'unknown', 1, ?)",
            vec![
                text("s-alpha"),
                text("E:/lib/Alpha"),
                text("Alpha Series"),
                text("alpha series"),
                text(&library_id),
            ],
        )
        .await;
        exec(
            &db,
            "INSERT INTO series_items (series_id, comic_id, sort_order) VALUES (?, ?, 0)",
            vec![text("s-alpha"), text("c-s1")],
        )
        .await;
        upsert_series_search_doc(&db, "s-alpha")
            .await
            .expect("series search doc");

        let hit = fetch_series_browse_page(
            PageRequestDto {
                page: 1,
                page_size: 48,
            },
            SeriesFilterDto {
                library_id: Some(library_id.clone()),
                query: Some("Alpha".to_string()),
                ..Default::default()
            },
            SeriesGrouping::None,
            SeriesSortOptionDto {
                field: SeriesSortFieldDto::Name,
                descending: false,
            },
        )
        .await
        .expect("series hit browse");
        assert_eq!(hit.total_count, 1);

        let miss = fetch_series_browse_page(
            PageRequestDto {
                page: 1,
                page_size: 48,
            },
            SeriesFilterDto {
                library_id: Some(library_id),
                query: Some("11111111111".to_string()),
                ..Default::default()
            },
            SeriesGrouping::None,
            SeriesSortOptionDto {
                field: SeriesSortFieldDto::Name,
                descending: false,
            },
        )
        .await
        .expect("series zero-hit browse must succeed even when suggestions run");
        assert_eq!(miss.total_count, 0);
        assert!(miss.items.is_empty());
    });
}

#[test]
fn dictionary_correction_reads_tags_name_for_comic_suggest() {
    run(|db| async move {
        exec(
            &db,
            "INSERT INTO tags (name) VALUES (?)",
            vec![text("naruto")],
        )
        .await;
        let suggestions = suggest_comic_browse_relaxations(&db, "narutoo", false, None)
            .await
            .expect("suggest against tags.name");
        assert!(
            suggestions.iter().any(|s| {
                s.replacement_query
                    .as_deref()
                    .is_some_and(|q| q == "naruto")
                    && s.label.starts_with("试试")
            }),
            "expected dictionary correction from tags.name, got {suggestions:?}"
        );
    });
}

#[test]
fn suggest_filters_replace_query_that_only_hits_other_library() {
    run(|db| async move {
        insert_comic(&db, "c-a", "Alpha Only").await;
        insert_comic(&db, "c-b", "Beta Only").await;
        let lib_a = create_local_library("E:/lib-a", None)
            .await
            .expect("lib a");
        let lib_b = create_local_library("E:/lib-b", None)
            .await
            .expect("lib b");
        exec(
            &db,
            "UPDATE comics SET library_id = ? WHERE comic_id = ?",
            vec![text(&lib_a.library_id), text("c-a")],
        )
        .await;
        exec(
            &db,
            "UPDATE comics SET library_id = ? WHERE comic_id = ?",
            vec![text(&lib_b.library_id), text("c-b")],
        )
        .await;
        // Search docs follow comics.library_id via maintain path used by user-meta;
        // stamp docs directly for this fixture.
        for (comic_id, library_id, title) in [
            ("c-a", lib_a.library_id.as_str(), "Alpha Only"),
            ("c-b", lib_b.library_id.as_str(), "Beta Only"),
        ] {
            exec(
                &db,
                "INSERT OR REPLACE INTO comic_search_doc \
                 (comic_id, library_id, title, authors, tags, characters, parodies, description) \
                 VALUES (?, ?, ?, '', '', '', '', '')",
                vec![text(comic_id), text(library_id), text(title)],
            )
            .await;
        }

        let suggestions = suggest_comic_browse_relaxations(
            &db,
            "alpha+zzzznomatch",
            false,
            Some(&lib_b.library_id),
        )
        .await
        .expect("suggest");
        assert!(
            !suggestions.iter().any(|s| {
                s.replacement_query
                    .as_deref()
                    .is_some_and(|q| q.eq_ignore_ascii_case("alpha"))
            }),
            "alpha only exists in lib_a; lib_b-scoped suggest must drop it: {suggestions:?}"
        );

        let suggestions_a = suggest_comic_browse_relaxations(
            &db,
            "alpha+zzzznomatch",
            false,
            Some(&lib_a.library_id),
        )
        .await
        .expect("suggest a");
        assert!(
            suggestions_a.iter().any(|s| {
                s.replacement_query
                    .as_deref()
                    .is_some_and(|q| q.eq_ignore_ascii_case("alpha"))
            }),
            "lib_a must keep alpha relaxation: {suggestions_a:?}"
        );
    });
}

#[test]
fn multi_token_batch_verify_keeps_hitting_candidate() {
    run(|db| async move {
        // Browse tokens OR within a query: first-token miss can still leave a
        // drop-last candidate that hits via a later token.
        insert_comic(&db, "c-hit", "foo shippuden").await;
        let library_id = stamp_all_to_library(&db).await;
        exec(
            &db,
            "INSERT OR REPLACE INTO comic_search_doc \
             (comic_id, library_id, title, authors, tags, characters, parodies, description) \
             VALUES (?, ?, ?, '', '', '', '', '')",
            vec![text("c-hit"), text(&library_id), text("foo shippuden")],
        )
        .await;

        let suggestions = suggest_comic_browse_relaxations(
            &db,
            "zzzznomatch+foo+bar",
            false,
            Some(&library_id),
        )
        .await
        .expect("suggest");
        assert!(
            !suggestions.iter().any(|s| {
                s.replacement_query
                    .as_deref()
                    .is_some_and(|q| q == "zzzznomatch")
            }),
            "first-token miss must be filtered: {suggestions:?}"
        );
        assert!(
            suggestions.iter().any(|s| {
                s.replacement_query
                    .as_deref()
                    .is_some_and(|q| q == "zzzznomatch+foo")
            }),
            "batch verify must keep drop-last that still ORs a hit: {suggestions:?}"
        );
    });
}

#[test]
#[ignore = "optional large-fixture latency probe; not Hard Gate"]
fn large_library_instr_suggest_latency_probe() {
    // Local/Nightly: seed a large comic_search_doc fixture and time
    // short-token COUNT + zero-hit suggest. Gate: measure before claiming
    // scale wins; do not enable as Hard Gate without an approved slow track.
}
