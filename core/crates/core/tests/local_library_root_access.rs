#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::path::Path;

use hentai_core::{
    cancel_sync, comic_id_from_path, create_image_set_local_library, create_local_library,
    create_sync_handle, find_comic_by_id, init_db_at_path, list_libraries, sync_library,
    SyncLibraryPhaseDto, SyncLibraryProgressDto, SyncScanMode,
};
use tempfile::TempDir;

fn write_image_comic(dir: &Path) {
    std::fs::create_dir_all(dir).expect("mkdir comic");
    std::fs::write(dir.join("01.jpg"), b"fake-jpeg").expect("jpg");
}

fn last_done(events: &[SyncLibraryProgressDto]) -> &SyncLibraryProgressDto {
    events
        .iter()
        .rev()
        .find(|e| e.phase == SyncLibraryPhaseDto::Done)
        .expect("Done progress")
}

#[test]
fn local_sync_missing_root_ends_with_warning_not_silent_empty_align() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let missing = temp.path().join("does_not_exist");

        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init");
            let lib = create_local_library(&missing.to_string_lossy(), Some("Missing"))
                .await
                .expect("create");

            let handle = create_sync_handle();
            let mut events = Vec::new();
            sync_library(
                handle,
                SyncScanMode::Full,
                false,
                Some(lib.library_id.as_str()),
                vec![],
                |p| events.push(p),
            )
            .await
            .expect("sync");

            let done = last_done(&events);
            assert_eq!(events[0].current_library_id.as_ref(), Some(&lib.library_id));
            assert_eq!(done.current_library_id, None);
            assert_eq!(done.queued_library_ids, Some(vec![]));
            let message = done
                .error_message
                .as_deref()
                .expect("must surface unreadability, not silent empty success");
            assert!(
                message.contains("本地库"),
                "warning should name local root unreadability, got {message}"
            );
            assert!(
                done.removed_count.is_none() && done.added_count.is_none(),
                "must not report an empty replace plan when the root cannot be read"
            );
        });
    });
}

#[test]
fn sync_all_reports_only_remaining_targets_and_cancels_the_whole_run() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&temp.path().join("sync.sqlite"))
                .await
                .unwrap();
            let images = temp.path().join("images");
            std::fs::create_dir(&images).unwrap();
            create_image_set_local_library(&images.to_string_lossy(), Some("Images"))
                .await
                .unwrap();
            for name in ["missing", "comics"] {
                let root = temp.path().join(name);
                if name == "comics" {
                    write_image_comic(&root.join("vol1"));
                }
                create_local_library(&root.to_string_lossy(), Some(name))
                    .await
                    .unwrap();
            }
            let ids: Vec<_> = list_libraries()
                .await
                .unwrap()
                .into_iter()
                .map(|lib| lib.library_id)
                .collect();
            assert_eq!(ids.len(), 3);
            let mut events = Vec::new();
            sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                true,
                None,
                vec![],
                |p| events.push(p),
            )
            .await
            .unwrap();
            let done = events.pop().unwrap();
            assert_eq!(done.phase, SyncLibraryPhaseDto::Done);
            assert_eq!(done.current_library_id, None);
            assert_eq!(done.queued_library_ids, Some(vec![]));
            let mut active = None;
            let mut transitions = 0;
            for event in &events {
                if let Some(queue) = &event.queued_library_ids {
                    active = Some(&ids[transitions]);
                    transitions += 1;
                    assert_eq!(queue, &ids[transitions..]);
                }
                assert_eq!(event.current_library_id.as_ref(), active);
            }
            assert_eq!(transitions, 3);

            let handle = create_sync_handle();
            let mut started = Vec::new();
            sync_library(
                handle.clone(),
                SyncScanMode::Full,
                true,
                None,
                vec![],
                |p| {
                    if let Some(id) = p.current_library_id {
                        started.push(id);
                        cancel_sync(&handle);
                    }
                },
            )
            .await
            .unwrap();
            assert_eq!(started, &ids[..1]);
        });
    });
}

#[test]
fn local_sync_unreadable_root_keeps_existing_comics() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let root = temp.path().join("lib");
        std::fs::create_dir_all(&root).expect("mkdir");
        let comic_dir = root.join("vol1");
        write_image_comic(&comic_dir);

        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init");
            let lib = create_local_library(&root.to_string_lossy(), Some("Lib"))
                .await
                .expect("create");

            let handle = create_sync_handle();
            sync_library(
                handle,
                SyncScanMode::Full,
                false,
                Some(lib.library_id.as_str()),
                vec![],
                |_| {},
            )
            .await
            .expect("first sync");
            let comic_id = comic_id_from_path(&comic_dir.to_string_lossy());
            assert!(find_comic_by_id(&comic_id).await.unwrap().is_some());

            std::fs::remove_dir_all(&root).expect("remove root");

            let handle = create_sync_handle();
            let mut events = Vec::new();
            sync_library(
                handle,
                SyncScanMode::Full,
                false,
                Some(lib.library_id.as_str()),
                vec![],
                |p| events.push(p),
            )
            .await
            .expect("second sync");

            let done = last_done(&events);
            assert!(
                done.error_message.as_ref().is_some_and(|m| !m.is_empty()),
                "must warn when the saved root is gone or unreachable"
            );
            assert!(
                find_comic_by_id(&comic_id).await.unwrap().is_some(),
                "must not orphan-delete comics when the root cannot be read"
            );
        });
    });
}
