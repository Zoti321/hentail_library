#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::sync::artifact::*;
use hentai_core::*;

#[test]
fn sync_cover_preview_does_not_import_or_persist_thumbnail() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let library_root = root.join("library");
        let path = library_root.join("new");
        std::fs::create_dir_all(&path).unwrap();
        image::RgbImage::new(32, 48)
            .save(path.join("page.png"))
            .unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let library = create_local_library(&library_root.to_string_lossy(), None)
                .await
                .unwrap();
            let path = path.to_string_lossy();
            let id = hentai_core::resource::comic_id_for_path(&path);
            let bytes = hentai_core::thumbnail::preview_sync_cover(&library.library_id, &id, &path)
                .await
                .unwrap()
                .unwrap();
            assert_ne!(bytes, [] as [u8; 0]);
            assert!(find_thumbnail_by_comic_id(&id).await.unwrap().is_none());
            let plan = preview_library_sync_plan(&library.library_id)
                .await
                .unwrap();
            assert_eq!(plan.adds.len(), 1);
            let missing = hentai_core::thumbnail::preview_sync_cover(
                &library.library_id,
                "missing",
                &library_root.join("missing.cbz").to_string_lossy(),
            )
            .await
            .unwrap();
            assert!(missing.is_none());
            let outside = root.join("outside.cbz");
            common::write_cbz(&outside, 1);
            assert!(hentai_core::thumbnail::preview_sync_cover(
                &library.library_id,
                "outside",
                &outside.to_string_lossy()
            )
            .await
            .is_err());
        });
    });
}

async fn sync(library_id: &str) {
    sync_library(
        create_sync_handle(),
        SyncScanMode::Full,
        false,
        Some(library_id),
        vec![],
        |_| {},
    )
    .await
    .unwrap();
}

#[test]
fn dry_run_lists_adds_removes_and_eligible_migration() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let library_root = root.join("library");
        let old_folder = library_root.join("old");
        let old_path = old_folder.join("book.cbz");
        common::write_cbz(&old_path, 1);
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let library = create_local_library(&library_root.to_string_lossy(), None)
                .await
                .unwrap();
            sync(&library.library_id).await;
            let new_folder = library_root.join("new");
            std::fs::rename(&old_folder, &new_folder).unwrap();
            let plan = preview_library_sync_plan(&library.library_id)
                .await
                .unwrap();
            assert_eq!(plan.library_id, library.library_id);
            assert_eq!(plan.eligible_migrations.len(), 1);
            assert!(plan.ambiguous_migrations.is_empty());
            assert!(plan.removes.is_empty());
            assert!(plan.adds.is_empty());
            assert_eq!(
                plan.eligible_migrations[0].to_path,
                new_folder.join("book.cbz").to_string_lossy().to_string()
            );
        });
    });
}

#[test]
fn ambiguous_digest_never_auto_rekeys_until_confirmed() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let library_root = root.join("library");
        let a = library_root.join("a.cbz");
        let b = library_root.join("b.cbz");
        common::write_cbz(&a, 1);
        let bytes = std::fs::read(&a).unwrap();
        std::fs::write(&b, &bytes).unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let library = create_local_library(&library_root.to_string_lossy(), None)
                .await
                .unwrap();
            sync(&library.library_id).await;
            let id_a = comic_id_from_path(&a.to_string_lossy());
            update_comic_user_meta(
                &id_a,
                UpdateComicUserMetaDto {
                    title: Some("Title A".into()),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            std::fs::remove_file(&a).unwrap();
            std::fs::remove_file(&b).unwrap();
            let na = library_root.join("na.cbz");
            let nb = library_root.join("nb.cbz");
            std::fs::write(&na, &bytes).unwrap();
            std::fs::write(&nb, &bytes).unwrap();
            let plan = preview_library_sync_plan(&library.library_id)
                .await
                .unwrap();
            assert_eq!(plan.eligible_migrations.len(), 0);
            assert_eq!(plan.ambiguous_migrations.len(), 1);
            assert_eq!(plan.ambiguous_migrations[0].pairs.len(), 4);
            let new_a = comic_id_from_path(&na.to_string_lossy());
            let id = &library.library_id;
            let mode = SyncScanMode::Incremental;
            let key = start_library_sync_plan(id, mode);
            generate_library_sync_plan(id, &key, None).await.unwrap();
            assert!(
                apply_library_sync_plan(id, &key, mode, create_sync_handle(), None, |_| {})
                    .await
                    .is_err()
            );
            confirm_path_migration(id, &id_a, &new_a).await.unwrap();
            let reopened = read_library_sync_plan(id, &key).await.unwrap();
            assert_eq!(reopened.confirmed_migrations.len(), 1);
            for pair in reopened
                .ambiguous_migrations
                .iter()
                .flat_map(|bucket| &bucket.pairs)
            {
                if pair.status == "pending" {
                    reject_path_migration(id, &pair.from_comic_id, &pair.to_comic_id)
                        .await
                        .unwrap();
                }
            }
            discard_library_sync_plan(id, &key);
            let replacement = start_library_sync_plan(id, mode);
            generate_library_sync_plan(id, &replacement, None)
                .await
                .unwrap();
            let reviewed = read_library_sync_plan(id, &replacement).await.unwrap();
            assert_eq!(reviewed.confirmed_migrations.len(), 1);
            assert!(reviewed
                .ambiguous_migrations
                .iter()
                .flat_map(|bucket| &bucket.pairs)
                .all(|p| p.status != "pending"));
            apply_library_sync_plan(id, &replacement, mode, create_sync_handle(), None, |_| {})
                .await
                .unwrap();
            assert_eq!(
                find_comic_by_id(&new_a).await.unwrap().unwrap().title,
                "Title A"
            );
        });
    });
}

#[test]
fn rejected_pair_does_not_become_automatic_after_ambiguity_shrinks() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let library_root = root.join("library");
        let a = library_root.join("a.cbz");
        let b = library_root.join("b.cbz");
        common::write_cbz(&a, 1);
        let bytes = std::fs::read(&a).unwrap();
        std::fs::write(&b, &bytes).unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let library = create_local_library(&library_root.to_string_lossy(), None)
                .await
                .unwrap();
            sync(&library.library_id).await;
            let old_id = comic_id_from_path(&a.to_string_lossy());
            update_comic_user_meta(
                &old_id,
                UpdateComicUserMetaDto {
                    title: Some("Private title".into()),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            let na = library_root.join("na.cbz");
            let nb = library_root.join("nb.cbz");
            std::fs::rename(&a, &na).unwrap();
            std::fs::rename(&b, &nb).unwrap();
            let plan = preview_library_sync_plan(&library.library_id)
                .await
                .unwrap();
            assert_eq!(plan.ambiguous_migrations[0].pairs.len(), 4);
            let new_id = comic_id_from_path(&na.to_string_lossy());
            reject_path_migration(&library.library_id, &old_id, &new_id)
                .await
                .unwrap();
            // Restore one original so the remaining removed/added bucket is now 1:1.
            std::fs::rename(&nb, &b).unwrap();
            let plan = preview_library_sync_plan(&library.library_id)
                .await
                .unwrap();
            assert!(plan.eligible_migrations.is_empty());
            assert!(plan.confirmed_migrations.is_empty());
            assert!(plan.removes.iter().any(|row| row.comic_id == old_id));
            assert!(plan.adds.iter().any(|row| row.comic_id == new_id));
            sync(&library.library_id).await;
            assert_ne!(
                find_comic_by_id(&new_id).await.unwrap().unwrap().title,
                "Private title"
            );
        });
    });
}

#[test]
fn reject_migration_orphans_and_imports_without_rekey() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let library_root = root.join("library");
        let a = library_root.join("a.cbz");
        let b = library_root.join("b.cbz");
        common::write_cbz(&a, 2);
        let bytes = std::fs::read(&a).unwrap();
        std::fs::write(&b, &bytes).unwrap();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let library = create_local_library(&library_root.to_string_lossy(), None)
                .await
                .unwrap();
            sync(&library.library_id).await;
            let id_a = comic_id_from_path(&a.to_string_lossy());
            update_comic_user_meta(
                &id_a,
                UpdateComicUserMetaDto {
                    title: Some("Kept title".into()),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            std::fs::remove_file(&a).unwrap();
            std::fs::remove_file(&b).unwrap();
            let na = library_root.join("na.cbz");
            let nb = library_root.join("nb.cbz");
            std::fs::write(&na, &bytes).unwrap();
            std::fs::write(&nb, &bytes).unwrap();
            preview_library_sync_plan(&library.library_id)
                .await
                .unwrap();
            let new_a = comic_id_from_path(&na.to_string_lossy());
            reject_path_migration(&library.library_id, &id_a, &new_a)
                .await
                .unwrap();
            sync(&library.library_id).await;
            assert_eq!(find_comic_by_id(&new_a).await.unwrap().unwrap().title, "na");
        });
    });
}

#[test]
fn a_reviewed_plan_is_single_use_and_does_not_reparse_the_archive() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let folder = root.join("library");
        let file = folder.join("new.cbz");
        common::write_cbz(&file, 2);
        common::write_cbz(&folder.join("no-pages.zip"), 0);
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let lib = create_local_library(&folder.to_string_lossy(), None)
                .await
                .unwrap();
            let id = &lib.library_id;
            let mode = SyncScanMode::Full;
            let key = start_library_sync_plan(id, mode);
            assert_eq!(start_library_sync_plan(id, mode), key);
            generate_library_sync_plan(id, &key, None).await.unwrap();
            let review = read_library_sync_plan(id, &key).await.unwrap();
            assert_eq!(review.adds.len(), 1);
            // Same observation, different bytes. A second parse would lose the two pages.
            let meta = file.metadata().unwrap();
            std::fs::write(&file, vec![0; usize::try_from(meta.len()).unwrap()]).unwrap();
            std::fs::File::options()
                .write(true)
                .open(&file)
                .unwrap()
                .set_modified(meta.modified().unwrap())
                .unwrap();
            apply_library_sync_plan(id, &key, mode, create_sync_handle(), None, |_| {})
                .await
                .unwrap();
            assert_eq!(
                find_comic_by_id(&review.adds[0].comic_id)
                    .await
                    .unwrap()
                    .unwrap()
                    .page_count,
                2
            );
            assert!(read_library_sync_plan(id, &key).await.is_err());
        });
    });
}

#[test]
fn plans_refuse_supersession_external_drift_and_library_scoped_writes() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let dir = root.join("library");
        let a = dir.join("a.cbz");
        common::write_cbz(&a, 1);
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&root.join("db.sqlite")).await.unwrap();
            let lib = create_local_library(&dir.to_string_lossy(), None)
                .await
                .unwrap();
            let id = &lib.library_id;
            sync(id).await;
            let mode = SyncScanMode::Incremental;
            let first = start_library_sync_plan(id, SyncScanMode::Full);
            let key = start_library_sync_plan(id, mode);
            assert!(generate_library_sync_plan(id, &first, None).await.is_err());
            discard_library_sync_plan(id, &first);
            generate_library_sync_plan(id, &key, None).await.unwrap();
            common::write_cbz(&dir.join("b.cbz"), 2);
            assert!(
                apply_library_sync_plan(id, &key, mode, create_sync_handle(), None, |_| {})
                    .await
                    .is_err()
            );
            let key = start_library_sync_plan(id, mode);
            generate_library_sync_plan(id, &key, None).await.unwrap();
            let other = root.join("other");
            common::write_cbz(&other.join("other.cbz"), 2);
            let other = create_local_library(&other.to_string_lossy(), None)
                .await
                .unwrap();
            sync(&other.library_id).await;
            assert_eq!(
                read_library_sync_plan(id, &key).await.unwrap().adds.len(),
                1
            );
            update_comic_user_meta(
                &comic_id_from_path(&a.to_string_lossy()),
                UpdateComicUserMetaDto {
                    title: Some("edited".into()),
                    authors: Some(vec!["Old name".into()]),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            assert!(
                apply_library_sync_plan(id, &key, mode, create_sync_handle(), None, |_| {})
                    .await
                    .is_err()
            );
            assert!(
                find_comic_by_id(&comic_id_from_path(&dir.join("b.cbz").to_string_lossy()))
                    .await
                    .unwrap()
                    .is_none()
            );
            let key = start_library_sync_plan(id, mode);
            generate_library_sync_plan(id, &key, None).await.unwrap();
            rename_author("Old name", "New name").await.unwrap();
            assert!(read_library_sync_plan(id, &key).await.is_err());
            let key = start_library_sync_plan(id, mode);
            generate_library_sync_plan(id, &key, None).await.unwrap();
            sync(id).await;
            assert!(read_library_sync_plan(id, &key).await.is_err());
        });
    });
}
