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
fn legacy_merge_refreshes_target_only_comic_and_series_alias_search() {
    use hentai_core::chip_catalog::*;
    use hentai_core::*;
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("merge_alias_search.sqlite")).await.unwrap();
            let library = create_local_library("E:/alias-search", None).await.unwrap();
            let db = connection().unwrap();
            seed_comic(&db, "source-only", &library.library_id, "E:/alias-search/source.cbz").await;
            seed_comic(&db, "target-only", &library.library_id, "E:/alias-search/target.cbz").await;
            db.execute(Statement::from_sql_and_values(sea_orm::DatabaseBackend::Sqlite,
                "INSERT INTO series(series_id,folder_path,name,name_sort_key,serialization_status,total_count,library_id) VALUES('target-series','E:/alias-search','Target collection','target collection','unknown',1,?)",
                [library.library_id.clone().into()])).await.unwrap();
            db.execute_unprepared("INSERT INTO series_items(series_id,comic_id,sort_order) VALUES('target-series','target-only',0)").await.unwrap();
            for (facet, semantic, rename) in [(JunctionNamedFacet::Tag,"Tag",false),(JunctionNamedFacet::Parody,"Parody",true),(JunctionNamedFacet::Character,"Character",false)] {
                let catalog = list_chip_catalogs().await.unwrap().into_iter().find(|c|c.semantic.as_deref()==Some(semantic)).unwrap();
                let source = format!("{semantic}Source"); let target = format!("{semantic}Target"); let alias = format!("{semantic}Alternative");
                create_metadata_chip(catalog.id,source.clone(),String::new(),vec![ChipAlias{name:alias.clone()}]).await.unwrap();
                create_metadata_chip(catalog.id,target.clone(),String::new(),vec![]).await.unwrap();
                replace_comic_named_facet(&db,facet,"source-only",std::slice::from_ref(&source)).await.unwrap();
                replace_comic_named_facet(&db,facet,"target-only",std::slice::from_ref(&target)).await.unwrap();
                search::refresh_search_docs_for_comic_ids(&db,&["source-only".into(),"target-only".into()]).await.unwrap();
                if rename { rename_named_facet_name(facet,&source,&target).await.unwrap(); }
                else { merge_named_facet_name(facet,&source,&target).await.unwrap(); }
                for query in [source,alias] {
                    let comics=fetch_comics_page(PageRequestDto{page:1,page_size:20},ComicFilterDto{library_id:Some(library.library_id.clone()),query:Some(query.clone()),..Default::default()},ComicGrouping::None,ComicSortOptionDto::default()).await.unwrap();
                    let mut ids=comics.items.iter().map(|c|c.comic_id.as_str()).collect::<Vec<_>>();ids.sort_unstable();
                    assert_eq!(ids,vec!["source-only","target-only"],"{query}");
                    let series=fetch_series_page(PageRequestDto{page:1,page_size:20},SeriesFilterDto{library_id:Some(library.library_id.clone()),query:Some(query.clone()),..Default::default()},SeriesGrouping::None,SeriesSortOptionDto::default()).await.unwrap();
                    assert_eq!(series.items.iter().map(|s|s.series_id.as_str()).collect::<Vec<_>>(),vec!["target-series"],"{query}");
                }
            }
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
