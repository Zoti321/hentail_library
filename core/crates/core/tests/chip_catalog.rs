#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]
mod common;
use hentai_core::{chip_catalog::selection::*, chip_catalog::*, *};
use sea_orm::{ConnectionTrait, Database, DatabaseBackend, Statement};
use sea_orm_migration::MigratorTrait;

async fn sql(db: &impl ConnectionTrait, text: &str) {
    db.execute_unprepared(text).await.expect("fixture SQL");
}
async fn seed_comics(library: &str, count: usize) {
    let db = connection().unwrap();
    for n in 1..=count {
        db.execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,
            "INSERT INTO comics(comic_id,library_id,path,resource_type,resource_size,created_at,last_updated_at) VALUES(?,?,?,'cbz',1,1,1)",
            [format!("c{n}").into(),library.into(),format!("E:/chips/{n}.cbz").into()])).await.unwrap();
        sql(&db,&format!("INSERT INTO comic_meta(comic_id,title,page_count,content_rating) VALUES('c{n}','Comic {n}',1,'unknown')")).await;
    }
}

#[test]
fn per_comic_same_chip_and_database_failure_are_atomic() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("atomic.sqlite")).await.unwrap();
            let library=create_local_library("E:/chips",None).await.unwrap(); seed_comics(&library.library_id,3).await;
            let tag=list_chip_catalogs().await.unwrap().into_iter().find(|c|c.semantic.as_deref()==Some("Tag")).unwrap();
            let chip=create_metadata_chip(tag.id,"same".into(),String::new(),vec![]).await.unwrap();
            let db=connection().unwrap();
            replace_comic_named_facet(&db,JunctionNamedFacet::Tag,"c1",&["same".into()]).await.unwrap();
            let author=add_author("Stable Author").await.unwrap();
            assert_eq!(selection_library_id("c1").await.unwrap(),library.library_id);
            assert!(selection_library_id("missing").await.is_err());
            let baseline=read_comic_chip_selection(library.library_id.clone(),vec!["c1".into(),"c2".into(),"c3".into()]).await.unwrap();
            let drafts=vec![ComicChipDraft{comic_id:"c1".into(),catalogs:vec![ComicCatalogDraft{catalog_id:tag.id,chip_ids:vec![]}],description:Some(String::new()),..Default::default()},
                ComicChipDraft{comic_id:"c2".into(),catalogs:vec![ComicCatalogDraft{catalog_id:tag.id,chip_ids:vec![chip.id]}],author_ids:Some(vec![author.id]),published_at:Some(ChipPublishedAtValue::Set(0)),..Default::default()}];
            let preview=preview_comic_chip_drafts(library.library_id.clone(),baseline.clone(),drafts.clone()).await.unwrap();
            assert_eq!(preview.changes.len(),2); assert_eq!(preview.unchanged,1);
            sql(&db,"CREATE TRIGGER block_second_chip BEFORE INSERT ON comic_chips WHEN NEW.comic_id='c2' BEGIN SELECT RAISE(ABORT,'injected batch failure'); END;").await;
            assert!(apply_comic_chip_drafts(library.library_id.clone(),baseline.clone(),drafts.clone(),true).await.is_err());
            assert_eq!(read_comic_chip_selection(library.library_id.clone(),vec!["c1".into(),"c2".into(),"c3".into()]).await.unwrap(),baseline);
            sql(&db,"DROP TRIGGER block_second_chip").await;
            apply_comic_chip_drafts(library.library_id.clone(),baseline,drafts,true).await.unwrap();
            assert_eq!(find_comic_by_id("c1").await.unwrap().unwrap().tags,Vec::<String>::new());
            let second=find_comic_by_id("c2").await.unwrap().unwrap();assert_eq!(second.tags,vec!["same"]);assert_eq!(second.published_at,Some(0));assert!(second.locks.published_at);assert_eq!(second.authors[0].id,Some(author.id));
            let third=find_comic_by_id("c3").await.unwrap().unwrap();assert!(!third.locks.tags);assert!(!third.locks.published_at);
        });
    });
}

#[test]
fn custom_associations_and_locks_follow_public_root_remapping() {
    common::with_local_library(
        "chips-rekey.sqlite",
        &[("one.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let comics = fetch_comics_page(
                    PageRequestDto {
                        page: 1,
                        page_size: 20,
                    },
                    ComicFilterDto {
                        library_id: Some(library.library_id.clone()),
                        ..Default::default()
                    },
                    ComicGrouping::None,
                    ComicSortOptionDto::default(),
                )
                .await
                .unwrap();
                let old_id = comics.items[0].comic_id.clone();
                let catalog = create_chip_catalog("Style".into()).await.unwrap();
                let chip =
                    create_metadata_chip(catalog.id, "Watercolor".into(), String::new(), vec![])
                        .await
                        .unwrap();
                let baseline =
                    read_comic_chip_selection(library.library_id.clone(), vec![old_id.clone()])
                        .await
                        .unwrap();
                apply_comic_chip_drafts(
                    library.library_id.clone(),
                    baseline,
                    vec![ComicChipDraft {
                        comic_id: old_id.clone(),
                        catalogs: vec![ComicCatalogDraft {
                            catalog_id: catalog.id,
                            chip_ids: vec![chip.id],
                        }],
                        ..Default::default()
                    }],
                    false,
                )
                .await
                .unwrap();
                let new_root = format!("{}-moved", library.root_path);
                std::fs::rename(&library.root_path, &new_root).unwrap();
                update_local_library_root(&library.library_id, &new_root)
                    .await
                    .unwrap();
                let comics = fetch_comics_page(
                    PageRequestDto {
                        page: 1,
                        page_size: 20,
                    },
                    ComicFilterDto {
                        library_id: Some(library.library_id.clone()),
                        ..Default::default()
                    },
                    ComicGrouping::None,
                    ComicSortOptionDto::default(),
                )
                .await
                .unwrap();
                let id = comics.items[0].comic_id.clone();
                assert_ne!(id, old_id);
                let persisted = read_comic_chip_selection(library.library_id, vec![id])
                    .await
                    .unwrap();
                let value = persisted[0]
                    .catalogs
                    .iter()
                    .find(|c| c.catalog_id == catalog.id)
                    .unwrap();
                assert_eq!(value.chip_ids, vec![chip.id]);
                assert!(value.locked);
            });
        },
    );
}

#[test]
fn fresh_catalogs_restart_and_identity_compatibility() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        let path = temp.path().join("new.sqlite");
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&path).await.unwrap();
            let catalogs = list_chip_catalogs().await.unwrap();
            assert_catalog_reorder(&catalogs).await;
            assert_eq!(
                catalogs
                    .iter()
                    .map(|c| c.semantic.as_deref().unwrap())
                    .collect::<Vec<_>>(),
                ["Character", "Parody", "Tag"]
            );
            assert_eq!(
                list_metadata_chips(None).await.unwrap(),
                Vec::<MetadataChip>::new()
            );
            for c in &catalogs {
                create_metadata_chip(c.id, " same ".into(), String::new(), vec![])
                    .await
                    .unwrap();
                assert!(
                    create_metadata_chip(c.id, "same".into(), String::new(), vec![])
                        .await
                        .is_err()
                );
                assert!(
                    create_metadata_chip(c.id, " \t ".into(), String::new(), vec![])
                        .await
                        .is_err()
                );
                assert!(apply_chip_operation(
                    ChipOperation::DeleteCatalog { catalog_id: c.id },
                    true,
                    vec![],
                    vec![]
                )
                .await
                .is_err());
            }
            let before = list_metadata_chips(None).await.unwrap();
            assert_eq!(
                before
                    .iter()
                    .map(|c| c.id)
                    .collect::<std::collections::BTreeSet<_>>()
                    .len(),
                3
            );
            let old = resolve_legacy_chip("Tag".into(), "same".into())
                .await
                .unwrap()
                .unwrap();
            let hidden = ChipCatalog {
                visible: false,
                icon: "person".into(),
                color: "#008800".into(),
                name: "People".into(),
                ..catalogs[0].clone()
            };
            update_chip_catalog(hidden).await.unwrap();
            assert_eq!(list_metadata_chips(None).await.unwrap().len(), 3);
            assert!(update_chip_catalog(ChipCatalog {
                semantic: None,
                ..catalogs[0].clone()
            })
            .await
            .is_err());
            update_chip_catalog(catalogs[0].clone()).await.unwrap();
            rename_named_facet_name(JunctionNamedFacet::Tag, "same", "new")
                .await
                .unwrap();
            assert_eq!(
                resolve_legacy_chip("Tag".into(), "new".into())
                    .await
                    .unwrap(),
                Some(old)
            );
            assert!(list_metadata_chips(None)
                .await
                .unwrap()
                .iter()
                .find(|c| c.id == old)
                .unwrap()
                .aliases
                .iter()
                .any(|a| a.name == "same"));
            db::shutdown_db_async().await;
            init_db_at_path(&path).await.unwrap();
            assert_eq!(list_chip_catalogs().await.unwrap(), catalogs);
            assert_eq!(list_metadata_chips(None).await.unwrap().len(), 3);
        });
    });
}

#[test]
fn move_single_conflicts_preview_resolve_and_confirmed_delete_preserve_resources() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("single.sqlite"))
                .await
                .unwrap();
            let library = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&library.library_id, 1).await;
            let source = create_chip_catalog("source".into()).await.unwrap();
            let target = create_chip_catalog("target".into()).await.unwrap();
            let x = create_metadata_chip(source.id, "x".into(), String::new(), vec![])
                .await
                .unwrap();
            let y = create_metadata_chip(target.id, "y".into(), String::new(), vec![])
                .await
                .unwrap();
            let baseline = read_comic_chip_selection(library.library_id.clone(), vec!["c1".into()])
                .await
                .unwrap();
            apply_comic_chip_drafts(
                library.library_id.clone(),
                baseline,
                vec![ComicChipDraft {
                    comic_id: "c1".into(),
                    catalogs: vec![
                        ComicCatalogDraft {
                            catalog_id: source.id,
                            chip_ids: vec![x.id],
                        },
                        ComicCatalogDraft {
                            catalog_id: target.id,
                            chip_ids: vec![y.id],
                        },
                    ],
                    ..Default::default()
                }],
                false,
            )
            .await
            .unwrap();
            let single = ChipCatalog {
                single_select: true,
                ..target.clone()
            };
            assert!(preview_chip_catalog_update(single.clone())
                .await
                .unwrap()
                .is_empty());
            update_chip_catalog(single).await.unwrap();
            let operation = ChipOperation::Move {
                chip_ids: vec![x.id],
                target_catalog_id: target.id,
            };
            let preview = preview_chip_operation(operation.clone()).await.unwrap();
            assert_eq!(preview.single_conflicts.len(), 1);
            let before = list_metadata_chips(None).await.unwrap();
            assert!(
                apply_chip_operation(operation.clone(), true, vec![], vec![])
                    .await
                    .is_err()
            );
            assert_eq!(list_metadata_chips(None).await.unwrap(), before);
            apply_chip_operation(
                operation,
                true,
                vec![],
                vec![ChipSingleResolution {
                    owner_kind: "Comic".into(),
                    owner_id: "c1".into(),
                    catalog_id: target.id,
                    keep_chip_id: x.id,
                }],
            )
            .await
            .unwrap();
            let snapshot = read_comic_chip_selection(library.library_id.clone(), vec!["c1".into()])
                .await
                .unwrap();
            assert_eq!(
                snapshot[0]
                    .catalogs
                    .iter()
                    .find(|c| c.catalog_id == target.id)
                    .unwrap()
                    .chip_ids,
                vec![x.id]
            );
            assert!(list_metadata_chips(Some(target.id))
                .await
                .unwrap()
                .iter()
                .any(|c| c.id == x.id));
            assert!(
                update_metadata_chip(x.id, "y".into(), String::new(), vec![])
                    .await
                    .is_err()
            );
            assert_confirmed_delete(x.id, source.id).await;
        });
    });
}

#[test]
fn eight_comic_net_changes_preview_atomic_commit_and_noop() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("bulk.sqlite"))
                .await
                .unwrap();
            let library = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&library.library_id, 8).await;
            let tag = list_chip_catalogs()
                .await
                .unwrap()
                .into_iter()
                .find(|c| c.semantic.as_deref() == Some("Tag"))
                .unwrap();
            let campus = create_metadata_chip(tag.id, "校园".into(), String::new(), vec![])
                .await
                .unwrap();
            let pending = create_metadata_chip(tag.id, "待整理".into(), String::new(), vec![])
                .await
                .unwrap();
            seed_eight_facets().await;
            let ids = (1..=8).map(|n| format!("c{n}")).collect::<Vec<_>>();
            let baseline = read_comic_chip_selection(library.library_id.clone(), ids.clone())
                .await
                .unwrap();
            let drafts = ids
                .iter()
                .map(|id| ComicChipDraft {
                    comic_id: id.clone(),
                    catalogs: vec![ComicCatalogDraft {
                        catalog_id: tag.id,
                        chip_ids: vec![campus.id],
                    }],
                    ..Default::default()
                })
                .collect::<Vec<_>>();
            let preview = preview_comic_chip_drafts(
                library.library_id.clone(),
                baseline.clone(),
                drafts.clone(),
            )
            .await
            .unwrap();
            assert_eight_preview(&preview, campus.id, pending.id);
            assert_eq!(
                read_comic_chip_selection(library.library_id.clone(), ids.clone())
                    .await
                    .unwrap(),
                baseline
            );
            assert!(apply_comic_chip_drafts(
                library.library_id.clone(),
                baseline.clone(),
                drafts.clone(),
                false
            )
            .await
            .is_err());
            let committed = apply_comic_chip_drafts(
                library.library_id.clone(),
                baseline.clone(),
                drafts.clone(),
                true,
            )
            .await
            .unwrap();
            assert_eq!(committed.changes.len(), 4);
            let persisted = read_comic_chip_selection(library.library_id.clone(), ids.clone())
                .await
                .unwrap();
            for (n, s) in persisted.iter().enumerate() {
                assert_eq!(
                    s.catalogs
                        .iter()
                        .find(|c| c.catalog_id == tag.id)
                        .unwrap()
                        .locked,
                    [0, 5, 6, 7].contains(&n)
                );
            }
            assert_eq!(
                apply_comic_chip_drafts(
                    library.library_id.clone(),
                    persisted.clone(),
                    drafts,
                    true
                )
                .await
                .unwrap()
                .changes
                .len(),
                0
            );
            assert_clear_and_invalid_batch(&library, &tag, &campus, persisted, ids).await;
        });
    });
}

#[test]
fn catalog_merge_deduplicates_aliases_locks_and_rolls_back_conflicts() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("merge.sqlite"))
                .await
                .unwrap();
            let library = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&library.library_id, 1).await;
            let source = create_chip_catalog("source".into()).await.unwrap();
            let target = create_chip_catalog("target".into()).await.unwrap();
            let a = create_metadata_chip(
                source.id,
                "same".into(),
                "source description".into(),
                vec![ChipAlias {
                    name: "alias".into(),
                }],
            )
            .await
            .unwrap();
            let b = create_metadata_chip(
                target.id,
                "same".into(),
                "target description".into(),
                vec![],
            )
            .await
            .unwrap();
            let c = create_metadata_chip(source.id, "unique".into(), String::new(), vec![])
                .await
                .unwrap();
            let baseline = read_comic_chip_selection(library.library_id.clone(), vec!["c1".into()])
                .await
                .unwrap();
            apply_comic_chip_drafts(
                library.library_id.clone(),
                baseline,
                vec![ComicChipDraft {
                    comic_id: "c1".into(),
                    catalogs: vec![ComicCatalogDraft {
                        catalog_id: source.id,
                        chip_ids: vec![a.id, c.id],
                    }],
                    ..Default::default()
                }],
                false,
            )
            .await
            .unwrap();
            let operation = ChipOperation::MergeCatalog {
                source_id: source.id,
                target_id: target.id,
            };
            let before = list_metadata_chips(None).await.unwrap();
            let preview = preview_chip_operation(operation.clone()).await.unwrap();
            assert_eq!(preview.description_conflicts.len(), 1);
            assert_eq!(list_metadata_chips(None).await.unwrap(), before);
            assert!(
                apply_chip_operation(operation.clone(), true, vec![], vec![])
                    .await
                    .is_err()
            );
            assert_eq!(list_metadata_chips(None).await.unwrap(), before);
            let result = apply_chip_operation(
                operation,
                true,
                vec![ChipDescriptionResolution {
                    source_id: a.id,
                    target_id: b.id,
                    description: "chosen".into(),
                }],
                vec![],
            )
            .await
            .unwrap();
            assert_eq!(result.identity_changes.len(), 2);
            let chips = list_metadata_chips(Some(target.id)).await.unwrap();
            assert_eq!(chips.len(), 2);
            assert!(chips.iter().any(|chip| chip.id == c.id));
            let merged = chips.iter().find(|chip| chip.id == b.id).unwrap();
            assert_eq!(merged.description, "chosen");
            assert!(merged.aliases.iter().any(|a| a.name == "alias"));
            assert!(
                read_comic_chip_selection(library.library_id, vec!["c1".into()])
                    .await
                    .unwrap()[0]
                    .catalogs
                    .iter()
                    .find(|c| c.catalog_id == target.id)
                    .unwrap()
                    .locked
            );
        });
    });
}

#[test]
fn legacy_upgrade_failure_rolls_back_then_retry_preserves_unused_trash_and_author() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        let path = temp.path().join("legacy.sqlite");
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let db=Database::connect(format!("sqlite://{}?mode=rwc",path.to_string_lossy().replace('\\',"/"))).await.unwrap();
            let prior=u32::try_from(migration::Migrator::migrations().iter().position(|m|m.name().ends_with("chip_catalogs")).unwrap()).unwrap();
            migration::Migrator::up(&db,Some(prior)).await.unwrap();
            sql(&db,"INSERT INTO libraries(library_id,kind,root_path,name,enabled_format_groups,created_at) VALUES('lib','local','E:/legacy','Legacy','[]',1);
                INSERT INTO authors(id,name) VALUES(123,'Author');
                INSERT INTO tags(name) VALUES('same'),('\tsame\t'),('\u{2003}same\u{a0}'),('\t'),('unused'),('never-used');INSERT INTO characters(name) VALUES('\tsame\t');INSERT INTO parodies(name) VALUES('same');
                INSERT INTO comics(comic_id,library_id,path,resource_type,resource_size,created_at,last_updated_at,deleted_at) VALUES('trash','lib','E:/legacy/t.cbz','cbz',1,1,1,123);
                INSERT INTO comic_meta(comic_id,title,page_count,content_rating,tags_locked) VALUES('trash','Trash',1,'unknown',1);
                INSERT INTO comic_tags(comic_id,tag_name) VALUES('trash','same'),('trash','\tsame\t');INSERT INTO comic_characters VALUES('trash','\tsame\t');INSERT INTO comic_authors(comic_id,author_id) VALUES('trash',123);
                INSERT INTO image_sets(image_set_id,library_id,relative_path,name,created_at) VALUES('set','lib','set','Set',1);
                INSERT INTO artworks(artwork_id,library_id,image_set_id,title,trashed) VALUES('active','lib','set','Active',0),('recycled','lib','set','Recycled',1);
                INSERT INTO artwork_tags VALUES('active','\u{2003}same\u{a0}'),('recycled','unused');INSERT INTO image_set_tags VALUES('set','\u{2003}same\u{a0}');
                CREATE TRIGGER inject_failure BEFORE INSERT ON comic_search_doc BEGIN SELECT RAISE(ABORT,'injected migration failure'); END;").await;
            db.close().await.unwrap();
            let error = init_db_at_path(&path).await.unwrap_err();
            assert!(error.to_string().contains("empty"), "{error}");
            let db=Database::connect(format!("sqlite://{}?mode=rwc",path.to_string_lossy().replace('\\',"/"))).await.unwrap();
            assert!(db.query_one(Statement::from_string(DatabaseBackend::Sqlite,"SELECT 1 FROM sqlite_master WHERE name='chip_catalogs'")).await.unwrap().is_none());
            let names = db.query_all(Statement::from_string(DatabaseBackend::Sqlite,"SELECT name FROM tags")).await.unwrap();
            assert_eq!(names.len(), 6);
            assert!(names.iter().any(|row| row.try_get::<String>("", "name").unwrap() == "\tsame\t"));
            sql(&db,"DELETE FROM tags WHERE name=char(9)").await;
            db.close().await.unwrap();
            let error = init_db_at_path(&path).await.unwrap_err();
            assert!(error.to_string().contains("injected migration failure"), "{error}");
            let db=Database::connect(format!("sqlite://{}?mode=rwc",path.to_string_lossy().replace('\\',"/"))).await.unwrap();
            assert!(db.query_one(Statement::from_string(DatabaseBackend::Sqlite,"SELECT 1 FROM sqlite_master WHERE name='chip_catalogs'")).await.unwrap().is_none());
            sql(&db,"DROP TRIGGER inject_failure").await;db.close().await.unwrap();
            init_db_at_path(&path).await.unwrap();
            let chips=list_metadata_chips(None).await.unwrap();assert_eq!(chips.len(),5);assert_eq!(chips.iter().filter(|c|c.name=="same").count(),3);
            let same = resolve_legacy_chip("Tag".into(), "same".into()).await.unwrap().unwrap();
            assert_eq!(resolve_legacy_chip("Tag".into(), "\tsame\t".into()).await.unwrap(), Some(same));
            assert_ne!(resolve_legacy_chip("Character".into(), "same".into()).await.unwrap(), Some(same));
            assert_eq!(get_artwork_facets("lib","active").await.unwrap().tags,vec!["same"]);
            assert!(query_metadata_chips(None,MetadataChipSort::Usage,true).await.unwrap().iter().any(|c|c.name=="never-used"));
            assert_eq!(list_all_authors().await.unwrap()[0].id,123);
            assert_eq!(get_artwork_facets("lib","recycled").await.unwrap().tags,vec!["unused"]);
            assert_eq!(get_image_set_facet_cache("set").await.unwrap().tags,vec!["same"]);
            restore_artworks("lib",&["recycled".into()]).await.unwrap();
            assert_eq!(get_image_set_facet_cache("set").await.unwrap().tags,vec!["same","unused"]);
            trash_artworks("lib",&["recycled".into()]).await.unwrap();
            assert_eq!(get_image_set_facet_cache("set").await.unwrap().tags,vec!["same"]);
            restore_comics(vec!["trash".into()]).await.unwrap();
            let restored=find_comic_by_id("trash").await.unwrap().unwrap();assert_eq!(restored.tags,vec!["same"]);assert_eq!(restored.characters,vec!["same"]);assert!(restored.locks.tags);assert_eq!(restored.authors[0].id,Some(123));
            let found=fetch_comics_page(PageRequestDto{page:1,page_size:20},ComicFilterDto{library_id:Some("lib".into()),query:Some("same".into()),..Default::default()},ComicGrouping::None,ComicSortOptionDto::default()).await.unwrap();
            assert_eq!(found.items.iter().map(|c|c.comic_id.as_str()).collect::<Vec<_>>(),["trash"]);
            assert_upgraded_library_round_trip(&path).await;
        });
    });
}

async fn assert_upgraded_library_round_trip(path: &std::path::Path) {
    let source = create_chip_catalog("Temporary".into()).await.unwrap().id;
    let target = create_chip_catalog("Style".into()).await.unwrap().id;
    let create = |catalog| create_metadata_chip(catalog, "same".into(), String::new(), vec![]);
    let original = create(source).await.unwrap().id;
    let retained = create(target).await.unwrap().id;
    let read = || read_comic_chip_selection("lib".into(), vec!["trash".into()]);
    let edit = |baseline, catalog_id, chip_ids| {
        apply_comic_chip_drafts(
            "lib".into(),
            baseline,
            vec![ComicChipDraft {
                comic_id: "trash".into(),
                catalogs: vec![ComicCatalogDraft {
                    catalog_id,
                    chip_ids,
                }],
                ..Default::default()
            }],
            true,
        )
    };
    edit(read().await.unwrap(), source, vec![original])
        .await
        .unwrap();
    apply_chip_operation(
        ChipOperation::MergeCatalog {
            source_id: source,
            target_id: target,
        },
        true,
        vec![],
        vec![],
    )
    .await
    .unwrap();
    db::shutdown_db_async().await;
    init_db_at_path(path).await.unwrap();
    let browse = || {
        fetch_comics_page(
            PageRequestDto {
                page: 1,
                page_size: 10,
            },
            ComicFilterDto {
                library_id: Some("lib".into()),
                chips: ChipBrowse {
                    filters: vec![ChipFilter {
                        catalog_id: target,
                        mode: ChipMatch::Any,
                        chip_ids: vec![retained],
                    }],
                    group_catalog_id: None,
                },
                ..Default::default()
            },
            ComicGrouping::None,
            ComicSortOptionDto::default(),
        )
    };
    let expected = read().await.unwrap();
    assert!(expected[0]
        .catalogs
        .iter()
        .any(|value| value.catalog_id == target && value.locked && value.chip_ids == [retained]));
    assert_eq!(browse().await.unwrap().items[0].comic_id, "trash");
    let archive = export_comic_metadata(ExportComicMetadataOptions {
        include_orphan_facets: true,
        ..Default::default()
    })
    .await
    .unwrap();
    edit(expected.clone(), target, vec![]).await.unwrap();
    set_comic_chip_lock("trash".into(), target, false)
        .await
        .unwrap();
    assert!(browse().await.unwrap().items.is_empty());
    assert_eq!(import_comic_metadata(&archive).await.unwrap().applied, 1);
    let actual = read().await.unwrap();
    assert_eq!(actual[0].catalogs, expected[0].catalogs);
    assert_eq!(actual[0].author_ids, [123]);
    assert_eq!(browse().await.unwrap().items[0].comic_id, "trash");
    assert_author_visibility(retained).await;
}

async fn assert_author_visibility(retained: i64) {
    let counts = |show_r18| owner_chips("Author", "123", show_r18);
    let visible = counts(false).await.unwrap();
    assert!(visible
        .iter()
        .any(|value| value.chip_id == retained && value.count == 1));
    update_comic_user_meta(
        "trash",
        UpdateComicUserMetaDto {
            content_rating: Some("r18".into()),
            ..Default::default()
        },
    )
    .await
    .unwrap();
    assert!(counts(false).await.unwrap().is_empty());
    assert_eq!(counts(true).await.unwrap().len(), visible.len());
    trash_comics(vec!["trash".into()]).await.unwrap();
    assert!(counts(true).await.unwrap().is_empty());
    restore_comics(vec!["trash".into()]).await.unwrap();
    assert_eq!(counts(true).await.unwrap().len(), visible.len());
}

fn source_reviews() -> [hentai_core::chip_catalog::scraping::Review; 3] {
    use hentai_core::chip_catalog::scraping::Review;
    let rejected = Review {
        approved: false,
        reviewed_removals: false,
    };
    let additions = Review {
        approved: true,
        reviewed_removals: false,
    };
    let removals = Review {
        approved: true,
        reviewed_removals: true,
    };
    [rejected, additions, removals]
}

#[test]
fn classification_source_review_scopes_contributions_and_undo() {
    use hentai_core::chip_catalog::scraping::*;
    let [rejected, additions, removals] = source_reviews();
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("source.sqlite"))
                .await
                .unwrap();
            let library = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&library.library_id, 1).await;
            let style = create_chip_catalog("Style".into()).await.unwrap();
            let proposal = Proposal {
                comic_id: "c1".into(),
                source: "A".into(),
                entry: "123".into(),
                field: "style".into(),
                names: vec![" Blue ".into()],
                complete: true,
            };
            assert_eq!(preview(&proposal).await.unwrap().add, Vec::<String>::new());
            let mut rule = SourceRule {
                source: "A".into(),
                field: "style".into(),
                target: Destination::Catalog(style.id),
                policy: Policy::Replace,
                allow_create: false,
            };
            configure(&rule).await.unwrap();
            assert_eq!(preview(&proposal).await.unwrap().missing, ["Blue"]);
            rule.allow_create = true;
            configure(&rule).await.unwrap();
            let plan = preview(&proposal).await.unwrap();
            assert_eq!(plan.add, ["Blue"]);
            assert!(apply("1", &plan, rejected).await.is_err());
            assert_eq!(
                list_metadata_chips(Some(style.id)).await.unwrap(),
                Vec::<MetadataChip>::new()
            );
            apply("1", &plan, additions).await.unwrap();
            apply("1", &plan, additions).await.unwrap();
            let other = Proposal {
                source: "B".into(),
                ..proposal.clone()
            };
            assert_eq!(preview(&other).await.unwrap().add, Vec::<String>::new());
            configure(&SourceRule {
                source: "B".into(),
                ..rule.clone()
            })
            .await
            .unwrap();
            apply("2", &preview(&other).await.unwrap(), additions)
                .await
                .unwrap();
            let mut withdraw = Proposal {
                names: vec![],
                complete: false,
                ..proposal.clone()
            };
            assert_eq!(
                preview(&withdraw).await.unwrap().remove,
                Vec::<String>::new()
            );
            withdraw.complete = true;
            let plan = preview(&withdraw).await.unwrap();
            assert_eq!(plan.remove, ["Blue"]);
            assert!(apply("3", &plan, additions).await.is_err());
            apply("3", &plan, removals).await.unwrap();
            assert_eq!(
                list_metadata_chips(Some(style.id)).await.unwrap()[0].comic_ids,
                ["c1"]
            );
            withdraw.source = "B".into();
            apply("4", &preview(&withdraw).await.unwrap(), removals)
                .await
                .unwrap();
            assert_eq!(
                list_metadata_chips(Some(style.id)).await.unwrap()[0].comic_ids,
                Vec::<String>::new()
            );
            undo("4").await.unwrap();
            assert_eq!(
                list_metadata_chips(Some(style.id)).await.unwrap()[0].comic_ids,
                ["c1"]
            );
            set_comic_chip_lock("c1".into(), style.id, true)
                .await
                .unwrap();
            assert_eq!(
                preview(&withdraw).await.unwrap().remove,
                Vec::<String>::new()
            );
            assert!(undo("3").await.is_err());
        });
    });
}

async fn assert_catalog_reorder(catalogs: &[ChipCatalog]) {
    let original_ids = catalogs.iter().map(|c| c.id).collect::<Vec<_>>();
    let reversed = original_ids.iter().copied().rev().collect::<Vec<_>>();
    reorder_chip_catalogs(reversed.clone()).await.unwrap();
    assert_eq!(
        list_chip_catalogs()
            .await
            .unwrap()
            .iter()
            .map(|c| c.id)
            .collect::<Vec<_>>(),
        reversed
    );
    assert!(reorder_chip_catalogs(vec![original_ids[0]; 3])
        .await
        .is_err());
    reorder_chip_catalogs(original_ids).await.unwrap();
}

async fn assert_confirmed_delete(chip_id: i64, source_id: i64) {
    let delete = ChipOperation::DeleteChips {
        chip_ids: vec![chip_id],
    };
    assert!(
        preview_chip_operation(delete.clone())
            .await
            .unwrap()
            .requires_confirmation
    );
    assert!(apply_chip_operation(delete.clone(), false, vec![], vec![])
        .await
        .is_err());
    apply_chip_operation(delete, true, vec![], vec![])
        .await
        .unwrap();
    assert!(find_comic_by_id("c1").await.unwrap().is_some());
    apply_chip_operation(
        ChipOperation::DeleteCatalog {
            catalog_id: source_id,
        },
        false,
        vec![],
        vec![],
    )
    .await
    .unwrap();
}

async fn assert_clear_and_invalid_batch(
    library: &LibraryDto,
    tag: &ChipCatalog,
    campus: &MetadataChip,
    persisted: Vec<ComicChipSnapshot>,
    ids: Vec<String>,
) {
    let clear = ComicChipDraft {
        comic_id: "c2".into(),
        catalogs: vec![ComicCatalogDraft {
            catalog_id: tag.id,
            chip_ids: vec![],
        }],
        description: Some(String::new()),
        ..Default::default()
    };
    let p = preview_comic_chip_drafts(
        library.library_id.clone(),
        persisted.clone(),
        vec![clear.clone()],
    )
    .await
    .unwrap();
    assert_eq!(p.changes.len(), 1);
    assert_eq!(p.changes[0].catalogs[0].removed, vec![campus.id]);
    let other = create_local_library("E:/other", None).await.unwrap();
    assert!(apply_comic_chip_drafts(
        other.library_id,
        persisted.clone(),
        vec![clear.clone()],
        true
    )
    .await
    .is_err());
    assert_eq!(
        read_comic_chip_selection(library.library_id.clone(), ids.clone())
            .await
            .unwrap(),
        persisted
    );
    let custom = create_chip_catalog("单选".into()).await.unwrap();
    update_chip_catalog(ChipCatalog {
        single_select: true,
        ..custom.clone()
    })
    .await
    .unwrap();
    let one = create_metadata_chip(custom.id, "one".into(), String::new(), vec![])
        .await
        .unwrap();
    let two = create_metadata_chip(custom.id, "two".into(), String::new(), vec![])
        .await
        .unwrap();
    let baseline = read_comic_chip_selection(library.library_id.clone(), ids)
        .await
        .unwrap();
    let invalid = ComicChipDraft {
        comic_id: "c3".into(),
        catalogs: vec![ComicCatalogDraft {
            catalog_id: custom.id,
            chip_ids: vec![one.id, two.id],
        }],
        ..Default::default()
    };
    assert!(apply_comic_chip_drafts(
        library.library_id.clone(),
        baseline.clone(),
        vec![clear, invalid],
        true
    )
    .await
    .is_err());
    assert_eq!(
        read_comic_chip_selection(
            library.library_id.clone(),
            baseline.iter().map(|c| c.comic_id.clone()).collect()
        )
        .await
        .unwrap(),
        baseline
    );
}

fn assert_eight_preview(preview: &ComicChipPreview, campus_id: i64, pending_id: i64) {
    assert_eq!(
        preview
            .changes
            .iter()
            .map(|d| d.before.comic_id.as_str())
            .collect::<Vec<_>>(),
        ["c1", "c6", "c7", "c8"]
    );
    assert_eq!(preview.unchanged, 4);
    let wire_fixture: serde_json::Value = serde_json::from_str(include_str!(
        "../../../tests/fixtures/chip_eight_preview.json"
    ))
    .unwrap();
    assert_eq!(serde_json::to_value(preview).unwrap(), wire_fixture);
    assert_eq!(
        preview
            .changes
            .iter()
            .flat_map(|d| &d.catalogs)
            .filter(|d| d.added.contains(&campus_id))
            .count(),
        3
    );
    assert_eq!(
        preview
            .changes
            .iter()
            .flat_map(|d| &d.catalogs)
            .filter(|d| d.removed.contains(&pending_id))
            .count(),
        3
    );
}

async fn seed_eight_facets() {
    let db = connection().unwrap();
    for n in 1..=8 {
        let mut names = vec![];
        if n <= 5 {
            names.push("校园".into());
        }
        if [1, 7, 8].contains(&n) {
            names.push("待整理".into());
        }
        replace_comic_named_facet(&db, JunctionNamedFacet::Tag, &format!("c{n}"), &names)
            .await
            .unwrap();
    }
}

#[test]
fn changing_to_single_requires_a_valid_choice_for_every_conflict() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("choices.sqlite"))
                .await
                .unwrap();
            let library = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&library.library_id, 1).await;
            let mut catalog = create_chip_catalog("Style".into()).await.unwrap();
            let x = create_metadata_chip(catalog.id, "X".into(), String::new(), vec![])
                .await
                .unwrap();
            let y = create_metadata_chip(catalog.id, "Y".into(), String::new(), vec![])
                .await
                .unwrap();
            let baseline = read_comic_chip_selection(library.library_id.clone(), vec!["c1".into()])
                .await
                .unwrap();
            apply_comic_chip_drafts(
                library.library_id,
                baseline,
                vec![ComicChipDraft {
                    comic_id: "c1".into(),
                    catalogs: vec![ComicCatalogDraft {
                        catalog_id: catalog.id,
                        chip_ids: vec![x.id, y.id],
                    }],
                    ..Default::default()
                }],
                false,
            )
            .await
            .unwrap();
            catalog.single_select = true;
            assert!(update_chip_catalog(catalog.clone()).await.is_err());
            assert_eq!(
                chip_resources(x.id, false).await.unwrap()[0].title,
                "Comic 1"
            );
            let resolution = ChipSingleResolution {
                owner_kind: "Comic".into(),
                owner_id: "c1".into(),
                catalog_id: catalog.id,
                keep_chip_id: y.id,
            };
            resolve_catalog_update(catalog, vec![resolution])
                .await
                .unwrap();
            assert!(chip_resources(x.id, false).await.unwrap().is_empty());
            assert_eq!(chip_resources(y.id, false).await.unwrap().len(), 1);
        });
    });
}

#[test]
fn exchange_and_backup_preserve_custom_identity_and_locks() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.path().join("round.sqlite"))
                .await
                .unwrap();
            let library = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&library.library_id, 1).await;
            let custom = create_chip_catalog("Style".into()).await.unwrap();
            for _ in 0..2 {
                import_dictionary(serde_json::json!({"tags":["Ink","Ink"]}), Some(custom.id))
                    .await
                    .unwrap();
            }
            let chips = list_metadata_chips(Some(custom.id)).await.unwrap();
            assert_eq!(chips.len(), 1);
            let id = chips[0].id;
            update_metadata_chip(
                id,
                "Ink".into(),
                "style".into(),
                vec![ChipAlias {
                    name: "Sumi".into(),
                }],
            )
            .await
            .unwrap();
            let dict = export_dictionary().await.unwrap();
            import_dictionary(serde_json::to_value(dict).unwrap(), None)
                .await
                .unwrap();
            assert_eq!(list_metadata_chips(Some(custom.id)).await.unwrap().len(), 1);
            let baseline = read_comic_chip_selection(library.library_id.clone(), vec!["c1".into()])
                .await
                .unwrap();
            apply_comic_chip_drafts(
                library.library_id,
                baseline,
                vec![ComicChipDraft {
                    comic_id: "c1".into(),
                    catalogs: vec![ComicCatalogDraft {
                        catalog_id: custom.id,
                        chip_ids: vec![id],
                    }],
                    ..Default::default()
                }],
                false,
            )
            .await
            .unwrap();
            let backup = export_comic_metadata(ExportComicMetadataOptions {
                include_orphan_facets: true,
                ..Default::default()
            })
            .await
            .unwrap();
            let expected = list_metadata_chips(Some(custom.id)).await.unwrap();
            db::shutdown_db_async().await;
            init_db_at_path(temp.path().join("restored.sqlite"))
                .await
                .unwrap();
            let lib = create_local_library("E:/chips", None).await.unwrap();
            seed_comics(&lib.library_id, 1).await;
            assert_eq!(import_comic_metadata(&backup).await.unwrap().applied, 1);
            assert_eq!(
                list_metadata_chips(Some(custom.id)).await.unwrap(),
                expected
            );
            let final_state = read_comic_chip_selection(lib.library_id, vec!["c1".into()])
                .await
                .unwrap();
            assert!(final_state[0]
                .catalogs
                .iter()
                .any(|c| c.catalog_id == custom.id && c.locked));
        });
    });
}
