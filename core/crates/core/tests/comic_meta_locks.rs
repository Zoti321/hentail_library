#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::{
    connection, find_comic_by_id, init_db_at_path, set_comic_meta_locks, update_comic_user_meta,
    SetComicMetaLocksDto, UpdateComicUserMetaDto,
};
use sea_orm::{ConnectionTrait, Statement};
use tempfile::TempDir;

async fn seed_comic(db: &impl ConnectionTrait) {
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "DELETE FROM comic_tags; DELETE FROM comic_authors; DELETE FROM comic_parodies; \
         DELETE FROM comic_characters; DELETE FROM comic_meta; DELETE FROM comics"
            .to_string(),
    ))
    .await
    .expect("clear");
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comics (comic_id, path, resource_type, resource_size, created_at, last_updated_at) \
         VALUES ('c1', 'E:/lib/a.cbz', 'cbz', 1, 1, 1)"
            .to_string(),
    ))
    .await
    .expect("seed comic");
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comic_meta (comic_id, title, content_rating, page_count) \
         VALUES ('c1', 'Old', 'unknown', 1)"
            .to_string(),
    ))
    .await
    .expect("seed meta");
}

fn test_png() -> Vec<u8> {
    let mut png = std::io::Cursor::new(Vec::new());
    image::DynamicImage::new_rgb8(2, 2)
        .write_to(&mut png, image::ImageFormat::Png)
        .unwrap();
    png.into_inner()
}

#[test]
fn catalog_preserves_early_dates_until_explicitly_cleared() {
    use hentai_core::catalog::{read, save, Edit, Target};
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let path = common::create_fixture_db(temp.path());
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&path).await.unwrap();
            let db = connection().unwrap();
            seed_comic(&db).await;
            db.execute_unprepared(
                "UPDATE comic_meta SET published_at=-86400000 WHERE comic_id='c1'",
            )
            .await
            .unwrap();
            let target = Target::Comic("c1".into());
            let mut profile = read(&target).await.unwrap();
            let proposal = Edit {
                published_at: Some(-172_800_000),
                ..Edit::default()
            };
            assert!(proposal
                .validate(&profile, hentai_core::catalog::Mode::Suggestion)
                .is_ok());
            assert!(Edit {
                published_at: Some(-1),
                ..Edit::default()
            }
            .validate(&profile, hentai_core::catalog::Mode::Suggestion)
            .is_err());
            for (edit, expected) in [
                (
                    Edit {
                        cover: Some(test_png()),
                        ..Edit::default()
                    },
                    Some(-86_400_000),
                ),
                (
                    Edit {
                        published_at: Some(-172_800_000),
                        ..Edit::default()
                    },
                    Some(-172_800_000),
                ),
                (
                    Edit {
                        published_at: Some(-1),
                        ..Edit::default()
                    },
                    None,
                ),
            ] {
                save(&target, &profile.version, &edit).await.unwrap();
                profile = read(&target).await.unwrap();
                assert_eq!(profile.published_at, expected);
            }
        });
    });
}

fn write_cover_archive(root: &std::path::Path) -> String {
    use std::io::Write;
    let source = root.join("source.cbz");
    let mut archive = zip::ZipWriter::new(std::fs::File::create(&source).unwrap());
    archive
        .start_file("page.png", zip::write::SimpleFileOptions::default())
        .unwrap();
    archive.write_all(&test_png()).unwrap();
    archive.finish().unwrap();
    source.to_str().unwrap().to_owned()
}

#[test]
fn reader_cover_replaces_override_atomically_for_comic_and_series() {
    use hentai_core::catalog::{cover, read, save, Edit, Target};
    use hentai_core::thumbnail::*;
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let path = common::create_fixture_db(temp.path());
        let source = write_cover_archive(temp.path());
        let source = source.as_str();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&path).await.unwrap();
            let db = connection().unwrap();
            seed_comic(&db).await;
            db.execute_unprepared(
                "INSERT INTO series(series_id,folder_path,name,serialization_status)
                 VALUES('s1','E:/lib','Series','unknown');
                 INSERT INTO series_items(series_id,comic_id,sort_order) VALUES('s1','c1',1)",
            )
            .await
            .unwrap();
            for (kind, target) in [
                ("comic", Target::Comic("c1".into())),
                ("series", Target::Series("s1".into())),
            ] {
                let replace = || async {
                    match &target {
                        Target::Comic(id) => {
                            set_comic_thumbnail_from_page(id, source, "cbz", 0).await
                        }
                        Target::Series(id) => {
                            set_series_thumbnail_from_page(id, "c1", source, "cbz", 0).await
                        }
                    }
                };
                let before = read(&target).await.unwrap();
                save(
                    &target,
                    &before.version,
                    &Edit {
                        cover: Some(test_png()),
                        ..Edit::default()
                    },
                )
                .await
                .unwrap();
                let uploaded = read(&target).await.unwrap();
                save(
                    &target,
                    &uploaded.version,
                    &Edit {
                        locks: [("cover".into(), false)].into(),
                        ..Edit::default()
                    },
                )
                .await
                .unwrap();
                let unlocked = read(&target).await.unwrap();
                let original = cover(&target).await.unwrap().unwrap();
                db.execute_unprepared(&format!(
                    "CREATE TRIGGER reject_cover BEFORE UPDATE ON {kind}_profile
                     BEGIN SELECT RAISE(ABORT,'blocked'); END"
                ))
                .await
                .unwrap();
                let notifications = hentai_core::revision::notify_count();
                assert!(replace().await.is_err());
                assert_eq!(notifications, hentai_core::revision::notify_count());
                assert_eq!(cover(&target).await.unwrap().unwrap(), original);
                assert_eq!(read(&target).await.unwrap().version, unlocked.version);
                assert!(db
                    .query_one(Statement::from_string(
                        sea_orm::DatabaseBackend::Sqlite,
                        format!("SELECT 1 FROM {kind}_thumbnails")
                    ))
                    .await
                    .unwrap()
                    .is_none());
                db.execute_unprepared("DROP TRIGGER reject_cover")
                    .await
                    .unwrap();
                replace().await.unwrap();
                assert_eq!(notifications + 1, hentai_core::revision::notify_count());
                let changed = read(&target).await.unwrap();
                assert!(!changed.has_cover);
                assert!(changed.locks.contains("cover"));
                assert_ne!(changed.version, unlocked.version);
                match target {
                    Target::Comic(id) => assert!(
                        find_thumbnail_by_comic_id(&id)
                            .await
                            .unwrap()
                            .unwrap()
                            .is_user_set
                    ),
                    Target::Series(id) => assert!(matches!(
                        resolve_series_cover(&id).await.unwrap(),
                        SeriesCoverSource::CustomThumbnail { .. }
                    )),
                }
            }
        });
    });
}

#[test]
fn catalog_locks_only_normalized_changes() {
    use hentai_core::catalog::{read, save, Credit, Edit, Target};
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let path = common::create_fixture_db(temp.path());
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&path).await.unwrap();
            let db = connection().unwrap();
            seed_comic(&db).await;
            let target = Target::Comic("c1".into());
            let before = read(&target).await.unwrap();
            let mut edit = Edit {
                title: Some(" Old ".into()),
                original: Some(" ".into()),
                description: Some("  ".into()),
                published_at: Some(-1),
                aliases: Some(vec![" A ".into()]),
                authors: Some(vec![
                    Credit {
                        name: " Z ".into(),
                        role: " Art ".into(),
                    },
                    Credit {
                        name: "A".into(),
                        role: String::new(),
                    },
                ]),
                tags: Some(vec![" Z ".into(), "A".into()]),
                create_tags: true,
                cover: Some(test_png()),
                ..Edit::default()
            };
            save(&target, &before.version, &edit).await.unwrap();
            let changed = read(&target).await.unwrap();
            assert_eq!(
                changed.locks.iter().map(String::as_str).collect::<Vec<_>>(),
                ["aliases", "authors", "cover", "tags"]
            );
            edit.locks = changed
                .locks
                .into_iter()
                .map(|field| (field, false))
                .collect();
            save(&target, &changed.version, &edit).await.unwrap();
            let unlocked = read(&target).await.unwrap();
            assert!(unlocked.locks.is_empty());
            edit.locks.clear();
            save(&target, &unlocked.version, &edit).await.unwrap();
            let same = read(&target).await.unwrap();
            assert_eq!(same.version, unlocked.version);
            assert!(same.locks.is_empty());
            edit.authors.as_mut().unwrap()[0].role = "Writer".into();
            save(&target, &same.version, &edit).await.unwrap();
            assert_eq!(
                read(&target).await.unwrap().locks,
                ["authors".into()].into()
            );
        });
    });
}

#[test]
fn catalog_rejects_reverted_edits_but_accepts_unrelated_writes() {
    use hentai_core::catalog::{read, save, Edit, Target};
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let path = common::create_fixture_db(temp.path());
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&path).await.unwrap();
            let db = connection().unwrap();
            seed_comic(&db).await;
            let target = Target::Comic("c1".into());
            let before = read(&target).await.unwrap();
            db.execute_unprepared("INSERT INTO comics(comic_id,path,resource_type,resource_size,created_at,last_updated_at) VALUES('c2','b','cbz',1,1,1); INSERT INTO comic_meta(comic_id,title,content_rating,page_count) VALUES('c2','B','unknown',1); UPDATE comic_meta SET title='BB' WHERE comic_id='c2';").await.unwrap();
            let edit = Edit { chinese: Some("中文".into()), volume: Some("第2卷".into()), ..Edit::default() };
            save(&target, &before.version, &edit).await.unwrap();
            let after = read(&target).await.unwrap();
            assert_eq!(after.display_title(), "中文 第2卷");
            assert!(after.locks.contains("chinese"));
            let mut fallback=read(&target).await.unwrap();
            fallback.chinese.clear();
            fallback.volume.clear();
            fallback.title="Book Vol. 2".into();
            fallback.original="原名".into();
            assert_eq!(fallback.display_title(),"原名 Vol. 2");
            fallback.original="原名 第2卷".into();
            assert_eq!(fallback.display_title(),"原名 第2卷");
            db.execute_unprepared("UPDATE comic_meta SET title_locked=1 WHERE comic_id='c1'; UPDATE comic_meta SET title_locked=0 WHERE comic_id='c1'").await.unwrap();
            assert!(save(&target, &after.version, &edit).await.is_err());
        });
    });
}

#[test]
fn catalog_series_dictionary_and_atomic_cover() {
    use hentai_core::catalog::{
        apply_in, cover, lookup_tag, read, save, Credit, Edit, Mode, Target,
    };
    use sea_orm::TransactionTrait;
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let path = common::create_fixture_db(temp.path());
        tokio::runtime::Runtime::new().unwrap().block_on(async {
 init_db_at_path(&path).await.unwrap();let db=connection().unwrap();seed_comic(&db).await;
 db.execute_unprepared("INSERT INTO tags(name) VALUES('Case'); INSERT INTO series(series_id,folder_path,name,serialization_status) VALUES('s1','E:/lib','Series','unknown'); INSERT INTO series_items(series_id,comic_id,sort_order) VALUES('s1','c1',1)").await.unwrap();
 let series=Target::Series("s1".into());let comic=Target::Comic("c1".into());
 let initial=read(&series).await.unwrap();let member=read(&comic).await.unwrap();
 assert_eq!(lookup_tag(&db," Case ").await.unwrap().as_deref(),Some("Case"));
 assert!(lookup_tag(&db,"case").await.unwrap().is_none());
 let mut edit=Edit{tags:Some(vec!["Case".into(),"case".into()]),authors:Some(vec![Credit{name:"Author".into(),role:"原作".into()}]),description:Some("Summary".into()),..Edit::default()};
 let notifications=hentai_core::revision::notify_count();
 assert!(save(&series,&initial.version,&edit).await.is_err());
 edit.create_tags=true;edit.cover=Some(vec![0,1]);
 assert!(save(&series,&initial.version,&edit).await.is_err());
 assert!(lookup_tag(&db,"case").await.unwrap().is_none());
 let mut png=std::io::Cursor::new(Vec::new());image::DynamicImage::new_rgb8(2,2).write_to(&mut png,image::ImageFormat::Png).unwrap();edit.cover=Some(png.into_inner());
 let txn=db.begin().await.unwrap();apply_in(&txn,&series,&initial.version,&edit,Mode::Suggestion).await.unwrap();txn.rollback().await.unwrap();
 assert!(lookup_tag(&db,"case").await.unwrap().is_none());
 assert_eq!(notifications,hentai_core::revision::notify_count());
 save(&series,&initial.version,&edit).await.unwrap();
 let changed=read(&series).await.unwrap();assert!(changed.locks.contains("authors"));assert_eq!(changed.authors[0].role,"原作");assert_eq!(changed.tags.len(),2);
 assert!(edit.validate(&changed,Mode::Suggestion).is_err());
 assert_eq!(read(&comic).await.unwrap().version,member.version);
 let original=cover(&series).await.unwrap().unwrap();
 edit.cover=Some(vec![0]);assert!(save(&series,&changed.version,&edit).await.is_err());assert_eq!(cover(&series).await.unwrap().unwrap(),original);
 edit.cover=Some(vec![]);edit.tags=Some(vec!["Case".into()]);save(&series,&changed.version,&edit).await.unwrap();
 assert!(cover(&series).await.unwrap().is_none());assert_eq!(read(&series).await.unwrap().tags["Case"],changed.tags["Case"]);assert!(lookup_tag(&db,"case").await.unwrap().is_some());
 });
    });
}

#[test]
fn update_comic_user_meta_locks_only_written_fields() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    title: Some("新标题".to_string()),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(comic.title, "新标题");
            assert!(comic.locks.title);
            assert!(!comic.locks.description);
            assert!(!comic.locks.content_rating);
            assert!(!comic.locks.authors);
            assert!(!comic.locks.tags);
        });
    });
}

#[test]
fn update_comic_user_meta_persists_languages_and_auto_locks() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    languages: Some(vec!["Chinese".to_string()]),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(comic.languages, vec!["Chinese".to_string()]);
            assert!(comic.locks.languages);
            assert!(!comic.locks.title);

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    languages: Some(vec![]),
                    ..Default::default()
                },
            )
            .await
            .expect("clear languages");

            let cleared = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(cleared.languages.len(), 0);
            assert!(cleared.locks.languages);
        });
    });
}

#[test]
fn update_comic_user_meta_persists_parodies_and_auto_locks() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    parodies: Some(vec!["Fate".to_string(), "原创".to_string()]),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            let mut names = comic.parodies.clone();
            names.sort();
            assert_eq!(names, vec!["Fate".to_string(), "原创".to_string()]);
            assert!(comic.locks.parodies);
            assert!(!comic.locks.title);

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    parodies: Some(vec![]),
                    ..Default::default()
                },
            )
            .await
            .expect("clear parodies");

            let cleared = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(cleared.parodies.len(), 0);
            assert!(cleared.locks.parodies);
        });
    });
}

#[test]
fn update_comic_user_meta_persists_characters_and_auto_locks() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    characters: Some(vec!["Saber".to_string(), "Rin".to_string()]),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            let mut names = comic.characters.clone();
            names.sort();
            assert_eq!(names, vec!["Rin".to_string(), "Saber".to_string()]);
            assert!(comic.locks.characters);
            assert!(!comic.locks.title);

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    characters: Some(vec![]),
                    ..Default::default()
                },
            )
            .await
            .expect("clear characters");

            let cleared = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(cleared.characters.len(), 0);
            assert!(cleared.locks.characters);
        });
    });
}

#[test]
fn set_comic_meta_locks_characters_without_changing_values() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    characters: Some(vec!["Saber".to_string()]),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            set_comic_meta_locks(
                "c1",
                SetComicMetaLocksDto {
                    characters: Some(false),
                    ..Default::default()
                },
            )
            .await
            .expect("set locks");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(comic.characters, vec!["Saber".to_string()]);
            assert!(!comic.locks.characters);
        });
    });
}

#[test]
fn set_comic_meta_locks_parodies_without_changing_values() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    parodies: Some(vec!["Fate".to_string()]),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            set_comic_meta_locks(
                "c1",
                SetComicMetaLocksDto {
                    parodies: Some(false),
                    ..Default::default()
                },
            )
            .await
            .expect("set locks");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(comic.parodies, vec!["Fate".to_string()]);
            assert!(!comic.locks.parodies);
        });
    });
}

#[test]
fn set_comic_meta_locks_languages_without_changing_values() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    languages: Some(vec!["English".to_string()]),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            set_comic_meta_locks(
                "c1",
                SetComicMetaLocksDto {
                    languages: Some(false),
                    ..Default::default()
                },
            )
            .await
            .expect("set locks");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(comic.languages, vec!["English".to_string()]);
            assert!(!comic.locks.languages);
        });
    });
}

#[test]
fn set_comic_meta_locks_changes_flags_without_changing_values() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_comic(&db).await;

            update_comic_user_meta(
                "c1",
                UpdateComicUserMetaDto {
                    title: Some("锁定标题".to_string()),
                    ..Default::default()
                },
            )
            .await
            .expect("update");

            set_comic_meta_locks(
                "c1",
                SetComicMetaLocksDto {
                    title: Some(false),
                    description: Some(true),
                    ..Default::default()
                },
            )
            .await
            .expect("set locks");

            let comic = find_comic_by_id("c1").await.expect("find").expect("exists");
            assert_eq!(comic.title, "锁定标题");
            assert!(!comic.locks.title);
            assert!(comic.locks.description);
        });
    });
}
