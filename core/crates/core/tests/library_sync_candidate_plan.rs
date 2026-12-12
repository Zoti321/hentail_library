#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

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
            confirm_path_migration(&library.library_id, &id_a, &new_a)
                .await
                .unwrap();
            sync(&library.library_id).await;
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
