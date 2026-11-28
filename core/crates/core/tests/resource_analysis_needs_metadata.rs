#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::resource_analysis::query_needs_metadata;
use hentai_core::{
    create_local_library, init_db_at_path, trash_comics, update_comic_user_meta, UpdateComicUserMetaDto,
};
use sea_orm::{ConnectionTrait, DatabaseBackend, DatabaseConnection, Statement, Value};
use tempfile::TempDir;

fn text(s: &str) -> Value {
    Value::String(Some(Box::new(s.to_string())))
}

async fn exec(db: &DatabaseConnection, sql: &str, values: Vec<Value>) {
    db.execute(Statement::from_sql_and_values(
        DatabaseBackend::Sqlite,
        sql,
        values,
    ))
    .await
    .expect(sql);
}

async fn insert_comic(db: &DatabaseConnection, comic_id: &str, library_id: &str, title: &str) {
    exec(
        db,
        "INSERT INTO comics (comic_id, library_id, path, resource_type, resource_size, created_at, last_updated_at)
         VALUES (?, ?, ?, 'cbz', 1, 1, 1)",
        vec![
            text(comic_id),
            text(library_id),
            text(&format!("E:/lib/{comic_id}.cbz")),
        ],
    )
    .await;
    let sort_key = hentai_core::util::compute_sort_key(title);
    exec(
        db,
        "INSERT INTO comic_meta (comic_id, title, title_sort_key, content_rating, page_count)
         VALUES (?, ?, ?, 'unknown', 1)",
        vec![text(comic_id), text(title), text(&sort_key)],
    )
    .await;
}

fn run<F: std::future::Future<Output = ()>>(body: impl FnOnce(DatabaseConnection, String) -> F) {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = temp.path().join("needs_metadata_queue.sqlite");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let library = create_local_library("E:/lib", Some("Lib"))
                .await
                .expect("library");
            let db = hentai_core::connection().expect("connection");
            body(db, library.library_id).await;
        });
    });
}

#[test]
fn queue_keeps_title_only_and_excludes_filled_metadata() {
    run(|db, library_id| async move {
        insert_comic(&db, "a-blank", &library_id, "Blank").await;
        insert_comic(&db, "b-tagged", &library_id, "Tagged").await;
        update_comic_user_meta(
            "b-tagged",
            UpdateComicUserMetaDto {
                tags: Some(vec!["yuri".to_string()]),
                ..Default::default()
            },
        )
        .await
        .unwrap();

        let rows = query_needs_metadata(Some(&library_id), true).await.unwrap();
        let ids: Vec<_> = rows.iter().map(|r| r.comic_id.as_str()).collect();
        assert_eq!(ids, vec!["a-blank"]);
        assert_eq!(rows[0].library_id, library_id);
        assert_eq!(rows[0].title, "Blank");
    });
}

#[test]
fn queue_respects_healthy_mode_trash_and_library_scope() {
    run(|db, library_id| async move {
        // Needs metadata requires content_rating=unknown, so an R18 comic never
        // qualifies; Healthy still applies the same show_r18 clause as other analysis APIs.
        insert_comic(&db, "a-blank", &library_id, "Alpha").await;
        insert_comic(&db, "b-r18-rated", &library_id, "Bravo").await;
        insert_comic(&db, "c-trashed", &library_id, "Charlie").await;
        update_comic_user_meta(
            "b-r18-rated",
            UpdateComicUserMetaDto {
                content_rating: Some("r18".to_string()),
                ..Default::default()
            },
        )
        .await
        .unwrap();
        trash_comics(vec!["c-trashed".to_string()]).await.unwrap();

        let other = create_local_library("E:/other", Some("Other"))
            .await
            .expect("other library");
        insert_comic(&db, "d-other", &other.library_id, "Delta").await;

        let healthy = query_needs_metadata(Some(&library_id), false)
            .await
            .unwrap();
        let healthy_ids: Vec<_> = healthy.iter().map(|r| r.comic_id.as_str()).collect();
        assert_eq!(healthy_ids, vec!["a-blank"]);
        assert!(!healthy_ids.contains(&"b-r18-rated"));

        let with_r18 = query_needs_metadata(Some(&library_id), true)
            .await
            .unwrap();
        let with_r18_ids: Vec<_> = with_r18.iter().map(|r| r.comic_id.as_str()).collect();
        assert_eq!(with_r18_ids, vec!["a-blank"]);
        assert!(
            !with_r18_ids.contains(&"b-r18-rated"),
            "R18 is not Needs metadata (rating must be unknown)"
        );
        assert!(!with_r18_ids.contains(&"c-trashed"));

        let scoped_other = query_needs_metadata(Some(&other.library_id), true)
            .await
            .unwrap();
        assert_eq!(
            scoped_other
                .iter()
                .map(|r| r.comic_id.as_str())
                .collect::<Vec<_>>(),
            vec!["d-other"]
        );

        let all = query_needs_metadata(None, true).await.unwrap();
        let all_ids: Vec<_> = all.iter().map(|r| r.comic_id.as_str()).collect();
        assert!(all_ids.contains(&"a-blank"));
        assert!(all_ids.contains(&"d-other"));
        assert!(!all_ids.contains(&"c-trashed"));
        assert!(!all_ids.contains(&"b-r18-rated"));
    });
}
