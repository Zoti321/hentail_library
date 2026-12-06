#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::fs;

use hentai_core::{
    add_comic_collection_members, comic_id_from_path, connection, create_comic_collection,
    create_local_library, create_sync_handle, delete_comic_collection, find_comic_by_id,
    get_comic_collection, init_db_at_path, list_comic_collections, remove_comic_collection_members,
    rename_comic_collection, reorder_comic_collection_members, sync_library, SyncScanMode,
};
use sea_orm::{ConnectionTrait, Statement};
use tempfile::TempDir;

fn write_cbz(path: &std::path::Path) {
    common::write_cbz(path, 1);
}

#[test]
fn collection_crud_and_ordered_membership_within_one_library() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("temp").keep();
        let root = temp.join("lib");
        fs::create_dir_all(root.join("a")).unwrap();
        write_cbz(&root.join("a/one.cbz"));
        write_cbz(&root.join("a/two.cbz"));
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.join("collections.sqlite"))
                .await
                .unwrap();
            let library = create_local_library(&root.to_string_lossy(), None)
                .await
                .unwrap();
            sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(&library.library_id),
                vec![],
                |_| {},
            )
            .await
            .unwrap();

            let one_id = comic_id_from_path(&root.join("a/one.cbz").to_string_lossy());
            let two_id = comic_id_from_path(&root.join("a/two.cbz").to_string_lossy());

            let created = create_comic_collection(&library.library_id, "  Favorites ")
                .await
                .unwrap();
            assert_eq!(created.name, "Favorites");
            assert_eq!(created.member_comic_ids, [] as [std::string::String; 0]);

            add_comic_collection_members(
                &library.library_id,
                &created.collection_id,
                &[one_id.clone(), two_id.clone()],
            )
            .await
            .unwrap();

            let listed = list_comic_collections(&library.library_id).await.unwrap();
            assert_eq!(listed.len(), 1);
            assert_eq!(
                listed[0].member_comic_ids,
                vec![one_id.clone(), two_id.clone()]
            );

            reorder_comic_collection_members(
                &library.library_id,
                &created.collection_id,
                &[two_id.clone(), one_id.clone()],
            )
            .await
            .unwrap();
            let reordered = get_comic_collection(&library.library_id, &created.collection_id)
                .await
                .unwrap();
            assert_eq!(
                reordered.member_comic_ids,
                vec![two_id.clone(), one_id.clone()]
            );

            remove_comic_collection_members(
                &library.library_id,
                &created.collection_id,
                std::slice::from_ref(&two_id),
            )
            .await
            .unwrap();
            rename_comic_collection(&library.library_id, &created.collection_id, "Best")
                .await
                .unwrap();
            let after = get_comic_collection(&library.library_id, &created.collection_id)
                .await
                .unwrap();
            assert_eq!(after.name, "Best");
            assert_eq!(after.member_comic_ids, vec![one_id.clone()]);

            delete_comic_collection(&library.library_id, &created.collection_id)
                .await
                .unwrap();
            assert_eq!(
                list_comic_collections(&library.library_id).await.unwrap(),
                [] as [hentai_core::ComicCollectionDto; 0]
            );
            assert!(find_comic_by_id(&one_id).await.unwrap().is_some());
        });
    });
}

#[test]
fn sync_folder_layout_change_keeps_membership_when_comic_identity_stable() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("temp").keep();
        let root = temp.join("lib");
        fs::create_dir_all(&root).unwrap();
        let comic_path = root.join("keep.cbz");
        write_cbz(&comic_path);
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.join("sync_keep.sqlite"))
                .await
                .unwrap();
            let library = create_local_library(&root.to_string_lossy(), None)
                .await
                .unwrap();
            sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(&library.library_id),
                vec![],
                |_| {},
            )
            .await
            .unwrap();
            let comic_id = comic_id_from_path(&comic_path.to_string_lossy());
            let collection = create_comic_collection(&library.library_id, "Keep")
                .await
                .unwrap();
            add_comic_collection_members(
                &library.library_id,
                &collection.collection_id,
                std::slice::from_ref(&comic_id),
            )
            .await
            .unwrap();

            // Add an unrelated file; sync must not clear membership of the stable comic.
            write_cbz(&root.join("extra.cbz"));
            sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(&library.library_id),
                vec![],
                |_| {},
            )
            .await
            .unwrap();

            let after = get_comic_collection(&library.library_id, &collection.collection_id)
                .await
                .unwrap();
            assert_eq!(after.member_comic_ids, vec![comic_id]);
        });
    });
}

#[test]
fn image_set_library_rejects_comic_collections() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("temp").keep();
        let root = temp.join("gallery");
        fs::create_dir_all(root.join("album")).unwrap();
        fs::write(root.join("album/01.jpg"), b"img").unwrap();
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.join("gallery.sqlite")).await.unwrap();
            let library =
                hentai_core::create_image_set_local_library(&root.to_string_lossy(), None)
                    .await
                    .unwrap();
            assert!(create_comic_collection(&library.library_id, "Nope")
                .await
                .is_err());
        });
    });
}

#[test]
fn purge_comic_cascades_collection_membership() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("temp").keep();
        let root = temp.join("lib");
        fs::create_dir_all(&root).unwrap();
        write_cbz(&root.join("gone.cbz"));
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.join("purge.sqlite")).await.unwrap();
            let library = create_local_library(&root.to_string_lossy(), None)
                .await
                .unwrap();
            sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(&library.library_id),
                vec![],
                |_| {},
            )
            .await
            .unwrap();
            let comic_id = comic_id_from_path(&root.join("gone.cbz").to_string_lossy());
            let collection = create_comic_collection(&library.library_id, "Temp")
                .await
                .unwrap();
            add_comic_collection_members(
                &library.library_id,
                &collection.collection_id,
                std::slice::from_ref(&comic_id),
            )
            .await
            .unwrap();

            hentai_core::trash_comics(vec![comic_id.clone()])
                .await
                .unwrap();
            hentai_core::purge_comics(vec![comic_id.clone()])
                .await
                .unwrap();

            let db = connection().unwrap();
            let rows = db
                .query_all(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!(
                        "SELECT comic_id FROM comic_collection_members WHERE collection_id = '{}'",
                        collection.collection_id
                    ),
                ))
                .await
                .unwrap();
            assert!(rows.is_empty());
        });
    });
}
