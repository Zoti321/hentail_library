#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::fs;

use hentai_core::{
    clear_all_reading, comic_id_from_path, create_local_library, create_sync_handle,
    fetch_comics_page, get_comic_reading_status, get_reading_by_comic_id, init_db_at_path,
    record_reading, restore_comics, set_comic_reading_status, sync_library, trash_comics,
    update_local_library_root, ComicFilterDto, ComicGrouping, ComicReadingStatus,
    ComicSortOptionDto, PageRequestDto, ReadingHistoryDto, SyncScanMode,
};
use sea_orm::{ConnectionTrait, Database, DatabaseBackend, Statement};
use tempfile::TempDir;

#[test]
fn old_library_upgrade_does_not_infer_a_personal_status_from_progress() {
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap().keep();
        let db_path = common::create_fixture_db(&temp);
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let legacy = Database::connect(format!("sqlite://{}", db_path.to_string_lossy().replace('\\', "/"))).await.unwrap();
            legacy.execute(Statement::from_sql_and_values(
                DatabaseBackend::Sqlite,
                "INSERT INTO comic_reading_histories (comic_id, title, last_read_time, page_index) VALUES (?, ?, ?, ?)",
                ["86408880d30b0de95ca959feb60a3b72dcb1889b".into(), "Legacy complete".into(), hentai_core::now_ms().into(), 41.into()],
            )).await.unwrap();
            legacy.close().await.unwrap();
            init_db_at_path(db_path).await.unwrap();
            for id in [
                "86408880d30b0de95ca959feb60a3b72dcb1889b",
                "af738b6b1b3bbfab9a0fd591459572509d7ef4d5",
                "e931fd412112e427f7335e127af79c8b0f87887b",
            ] {
                assert!(hentai_core::find_comic_by_id(id).await.unwrap().is_some());
                assert_eq!(get_comic_reading_status(id).await.unwrap(), None);
            }
        });
    });
}

#[test]
fn manual_status_can_be_selected_filtered_and_cleared_without_a_source() {
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap().keep();
        let root = temp.join("library");
        fs::create_dir_all(&root).unwrap();
        common::write_cbz(&root.join("one.cbz"), 2);
        common::write_cbz(&root.join("two.cbz"), 2);
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(temp.join("status.sqlite")).await.unwrap();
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
            let id = comic_id_from_path(&root.join("one.cbz").to_string_lossy());
            assert_eq!(get_comic_reading_status(&id).await.unwrap(), None);
            record_reading(&ReadingHistoryDto {
                comic_id: id.clone(),
                title: "one".into(),
                last_read_time_ms: hentai_core::now_ms(),
                page_index: Some(1),
                page_count: Some(2),
            })
            .await
            .unwrap();
            for status in [
                ComicReadingStatus::WantToRead,
                ComicReadingStatus::Reading,
                ComicReadingStatus::Read,
                ComicReadingStatus::OnHold,
                ComicReadingStatus::Dropped,
            ] {
                set_comic_reading_status(&id, Some(status)).await.unwrap();
                assert_eq!(get_comic_reading_status(&id).await.unwrap(), Some(status));
                assert_eq!(
                    get_reading_by_comic_id(&id)
                        .await
                        .unwrap()
                        .unwrap()
                        .page_index,
                    Some(1)
                );
                let page = fetch_comics_page(
                    PageRequestDto {
                        page: 1,
                        page_size: 20,
                    },
                    ComicFilterDto {
                        library_id: Some(library.library_id.clone()),
                        reading_status: Some(status),
                        ..ComicFilterDto::default()
                    },
                    ComicGrouping::None,
                    ComicSortOptionDto::default(),
                )
                .await
                .unwrap();
                assert_eq!(page.total_count, 1);
                assert_eq!(page.items[0].comic_id, id);
            }
            trash_comics(vec![id.clone()]).await.unwrap();
            restore_comics(vec![id.clone()]).await.unwrap();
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
            assert_eq!(
                get_comic_reading_status(&id).await.unwrap(),
                Some(ComicReadingStatus::Dropped)
            );
            clear_all_reading().await.unwrap();
            assert_eq!(
                get_comic_reading_status(&id).await.unwrap(),
                Some(ComicReadingStatus::Dropped)
            );
            let moved_root = temp.join("moved");
            fs::create_dir_all(&moved_root).unwrap();
            fs::copy(root.join("one.cbz"), moved_root.join("one.cbz")).unwrap();
            fs::copy(root.join("two.cbz"), moved_root.join("two.cbz")).unwrap();
            update_local_library_root(&library.library_id, &moved_root.to_string_lossy())
                .await
                .unwrap();
            let id = comic_id_from_path(&moved_root.join("one.cbz").to_string_lossy());
            assert_eq!(
                get_comic_reading_status(&id).await.unwrap(),
                Some(ComicReadingStatus::Dropped)
            );
            hentai_core::db::shutdown_db_async().await;
            init_db_at_path(temp.join("status.sqlite")).await.unwrap();
            assert_eq!(
                get_comic_reading_status(&id).await.unwrap(),
                Some(ComicReadingStatus::Dropped)
            );
            set_comic_reading_status(&id, None).await.unwrap();
            assert_eq!(get_comic_reading_status(&id).await.unwrap(), None);
            assert!(
                set_comic_reading_status("missing", Some(ComicReadingStatus::Read))
                    .await
                    .is_err()
            );
        });
    });
}
