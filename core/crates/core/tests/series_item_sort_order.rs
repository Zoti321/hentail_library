#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::sync::series_rebuild::rebuild_series_from_comics;
use hentai_core::{
    connection, find_series_by_id, init_db_at_path, list_series_ordered_comic_ids, revision,
    set_series_item_sort_order_locked, set_series_items_order, set_series_items_order_checked,
    update_series_item_sort_order,
};
use sea_orm::{ConnectionTrait, DatabaseConnection, Statement};
use tempfile::TempDir;

async fn seed_three_comics(db: &DatabaseConnection) {
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "DELETE FROM series_items; DELETE FROM series; DELETE FROM comic_meta; DELETE FROM comics"
            .to_string(),
    ))
    .await
    .expect("clear");
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comics (comic_id, path, resource_type, resource_size, created_at, last_updated_at) \
         VALUES ('c1', 'E:/lib/Series/vol1.cbz', 'cbz', 1, 1, 1), \
                ('c2', 'E:/lib/Series/vol2.cbz', 'cbz', 1, 1, 1), \
                ('c3', 'E:/lib/Series/vol3.cbz', 'cbz', 1, 1, 1)"
            .to_string(),
    ))
    .await
    .expect("seed comics");
    db.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comic_meta (comic_id, title, content_rating, page_count) \
         VALUES ('c1', 'Vol1', 'unknown', 1), \
                ('c2', 'Vol2', 'unknown', 1), \
                ('c3', 'Vol3', 'unknown', 1)"
            .to_string(),
    ))
    .await
    .expect("seed meta");
}

fn with_series(test: impl AsyncFnOnce(&DatabaseConnection, &str)) {
    common::with_global_db(|| {
        let temp = TempDir::new().unwrap();
        let db_path = common::create_fixture_db(temp.path());
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(&db_path).await.unwrap();
            let db = connection().unwrap();
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None).await.unwrap();
            let id = hentai_core::series_id_from_folder_path("E:/lib/Series");
            test(&db, &id).await;
        });
    });
}

async fn order_and_locks(id: &str) -> Vec<(String, f64, bool)> {
    find_series_by_id(id)
        .await
        .unwrap()
        .unwrap()
        .items
        .into_iter()
        .map(|item| (item.comic_id, item.sort_order, item.sort_order_locked))
        .collect()
}

async fn assert_conflict(id: &str, expected: Vec<String>) {
    let before = order_and_locks(id).await;
    let notifications = revision::notify_count();
    let mut target = expected.clone();
    target.swap(0, 1);
    assert!(!set_series_items_order_checked(id, expected, target)
        .await
        .unwrap());
    assert_eq!(before, order_and_locks(id).await);
    assert_eq!(notifications, revision::notify_count());
}

#[test]
fn checked_reorder_rejects_a_newer_manual_order_without_writing_or_notifying() {
    with_series(async |_, id| {
        let expected = list_series_ordered_comic_ids(id).await.unwrap();
        update_series_item_sort_order(id, "c3", 1.5).await.unwrap();
        assert_conflict(id, expected).await;
    });
}

#[test]
fn checked_reorder_rejects_members_removed_or_added_since_the_read() {
    with_series(async |_, id| {
        let all = list_series_ordered_comic_ids(id).await.unwrap();
        hentai_core::trash_comics(vec!["c3".into()]).await.unwrap();
        assert_conflict(id, all).await;
        let visible = list_series_ordered_comic_ids(id).await.unwrap();
        assert_eq!(visible, ["c1", "c2"]);
        hentai_core::restore_comics(vec!["c3".into()])
            .await
            .unwrap();
        assert_conflict(id, visible).await;
    });
}

#[test]
fn checked_reorder_rolls_back_earlier_updates_if_the_second_update_fails() {
    with_series(async |db, id| {
        db.execute_unprepared(
            "CREATE TRIGGER fail_second BEFORE UPDATE ON series_items
             WHEN OLD.comic_id = 'c1' AND EXISTS (
               SELECT 1 FROM series_items WHERE comic_id = 'c2' AND sort_order_locked = 1
             ) BEGIN SELECT RAISE(ABORT, 'second update'); END;",
        )
        .await
        .unwrap();
        let expected = list_series_ordered_comic_ids(id).await.unwrap();
        let target = ["c2", "c1", "c3"].map(String::from).to_vec();
        let before = order_and_locks(id).await;
        let notifications = revision::notify_count();
        let failure = set_series_items_order_checked(id, expected, target)
            .await
            .unwrap_err();
        assert!(failure.message.contains("second update"), "{failure:?}");
        assert_eq!(before, order_and_locks(id).await);
        assert_eq!(notifications, revision::notify_count());
    });
}

#[test]
fn checked_reorder_requires_a_changed_permutation_while_legacy_ignores_extras() {
    with_series(async |_, id| {
        let expected = list_series_ordered_comic_ids(id).await.unwrap();
        let before = order_and_locks(id).await;
        let notifications = revision::notify_count();
        assert!(
            !set_series_items_order_checked(id, expected.clone(), expected.clone())
                .await
                .unwrap()
        );
        let extras = ["c3", "c3", "invalid", "c1", "c2"]
            .map(String::from)
            .to_vec();
        assert!(
            set_series_items_order_checked(id, expected.clone(), extras.clone())
                .await
                .is_err()
        );
        assert!(
            set_series_items_order_checked(id, expected, vec!["c3".into()])
                .await
                .is_err()
        );
        assert_eq!(before, order_and_locks(id).await);
        assert_eq!(notifications, revision::notify_count());
        set_series_items_order(id, extras).await.unwrap();
        assert_eq!(
            list_series_ordered_comic_ids(id).await.unwrap(),
            ["c3", "c1", "c2"]
        );
    });
}

#[test]
fn checked_reorder_cannot_squeeze_a_member_between_adjacent_floats() {
    with_series(async |_, id| {
        update_series_item_sort_order(id, "c1", 1e20).await.unwrap();
        update_series_item_sort_order(id, "c3", 1e20_f64.next_up())
            .await
            .unwrap();
        let expected = list_series_ordered_comic_ids(id).await.unwrap();
        let before = order_and_locks(id).await;
        let notifications = revision::notify_count();
        let target = ["c1", "c2", "c3"].map(String::from).to_vec();
        assert!(set_series_items_order_checked(id, expected, target)
            .await
            .is_err());
        assert_eq!(before, order_and_locks(id).await);
        assert_eq!(notifications, revision::notify_count());
    });
}

#[test]
fn checked_reorder_preserves_large_anchor_and_survives_rebuild() {
    with_series(async |db, id| {
        update_series_item_sort_order(id, "c3", 1e20).await.unwrap();
        let expected = list_series_ordered_comic_ids(id).await.unwrap();
        let notifications = revision::notify_count();
        let target = ["c3", "c1", "c2"].map(String::from).to_vec();
        assert!(set_series_items_order_checked(id, expected, target.clone())
            .await
            .unwrap());
        assert_eq!(notifications + 1, revision::notify_count());
        assert_eq!(target, list_series_ordered_comic_ids(id).await.unwrap());
        let saved = order_and_locks(id).await;
        assert_eq!(saved[0].1.to_bits(), 1e20_f64.to_bits());
        assert!(saved
            .iter()
            .all(|(_, order, locked)| order.is_finite() && *locked));
        assert!(saved.windows(2).all(|pair| pair[0].1 < pair[1].1));
        rebuild_series_from_comics(db, None).await.unwrap();
        assert_eq!(saved, order_and_locks(id).await);
    });
}

#[test]
fn checked_reorder_interpolates_between_large_opposite_anchors_without_overflow() {
    with_series(async |_, id| {
        update_series_item_sort_order(id, "c1", f64::MIN)
            .await
            .unwrap();
        update_series_item_sort_order(id, "c3", f64::MAX)
            .await
            .unwrap();
        update_series_item_sort_order(id, "c2", f64::MIN)
            .await
            .unwrap();
        let expected = list_series_ordered_comic_ids(id).await.unwrap();
        let target = ["c2", "c1", "c3"].map(String::from).to_vec();
        assert!(set_series_items_order_checked(id, expected, target.clone())
            .await
            .unwrap());
        assert_eq!(target, list_series_ordered_comic_ids(id).await.unwrap());
        let saved = order_and_locks(id).await;
        assert!(saved[1].1.abs() < f64::EPSILON);
        assert!(saved.windows(2).all(|pair| pair[0].1 < pair[1].1));
    });
}

#[test]
fn update_series_item_sort_order_sets_value_locks_and_reorders() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None)
                .await
                .expect("rebuild");

            let series =
                find_series_by_id(&hentai_core::series_id_from_folder_path("E:/lib/Series"))
                    .await
                    .expect("find")
                    .expect("series exists");
            assert_eq!(series.items.len(), 3);

            update_series_item_sort_order(&series.series_id, "c3", 1.5)
                .await
                .expect("update sort order");

            let series = find_series_by_id(&series.series_id)
                .await
                .expect("find")
                .expect("series exists");
            let by_id: std::collections::HashMap<&str, &hentai_core::SeriesItemDto> = series
                .items
                .iter()
                .map(|i| (i.comic_id.as_str(), i))
                .collect();
            let c3 = by_id.get("c3").expect("c3");
            assert!((c3.sort_order - 1.5).abs() < f64::EPSILON);
            assert!(c3.sort_order_locked);

            let ordered: Vec<&str> = series.items.iter().map(|i| i.comic_id.as_str()).collect();
            assert_eq!(ordered, vec!["c1", "c3", "c2"]);
        });
    });
}

#[test]
fn rebuild_preserves_locked_sort_order_and_renumbers_unlocked() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None).await.expect("rebuild");

            let series_id = hentai_core::series_id_from_folder_path("E:/lib/Series");
            update_series_item_sort_order(&series_id, "c2", 2.5)
                .await
                .expect("lock c2 at 2.5");

            // New comic sorts between vol2 and vol3 by filename (vol2a after vol2, before vol3).
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                "INSERT INTO comics (comic_id, path, resource_type, resource_size, created_at, last_updated_at) \
                 VALUES ('c2a', 'E:/lib/Series/vol2a.cbz', 'cbz', 1, 1, 1)"
                    .to_string(),
            ))
            .await
            .expect("insert comic");
            db.execute(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                "INSERT INTO comic_meta (comic_id, title, content_rating, page_count) \
                 VALUES ('c2a', 'Vol2a', 'unknown', 1)"
                    .to_string(),
            ))
            .await
            .expect("insert meta");

            rebuild_series_from_comics(&db, None).await.expect("rebuild again");

            let series = find_series_by_id(&series_id)
                .await
                .expect("find")
                .expect("series exists");
            let by_id: std::collections::HashMap<&str, &hentai_core::SeriesItemDto> = series
                .items
                .iter()
                .map(|i| (i.comic_id.as_str(), i))
                .collect();

            let c2 = by_id.get("c2").expect("c2");
            assert!((c2.sort_order - 2.5).abs() < f64::EPSILON);
            assert!(c2.sort_order_locked);

            // Natural order: vol1, vol2, vol2a, vol3 → unlocked get 1,2,3,4; c2 stays 2.5 locked.
            assert!((by_id.get("c1").expect("c1").sort_order - 1.0).abs() < f64::EPSILON);
            assert!(!by_id.get("c1").expect("c1").sort_order_locked);
            assert!((by_id.get("c2a").expect("c2a").sort_order - 3.0).abs() < f64::EPSILON);
            assert!(!by_id.get("c2a").expect("c2a").sort_order_locked);
            assert!((by_id.get("c3").expect("c3").sort_order - 4.0).abs() < f64::EPSILON);
            assert!(!by_id.get("c3").expect("c3").sort_order_locked);
        });
    });
}

#[test]
fn unlock_sort_order_allows_rebuild_to_renumber() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None)
                .await
                .expect("rebuild");

            let series_id = hentai_core::series_id_from_folder_path("E:/lib/Series");
            update_series_item_sort_order(&series_id, "c3", 1.5)
                .await
                .expect("lock c3");

            set_series_item_sort_order_locked(&series_id, "c3", false)
                .await
                .expect("unlock c3");

            rebuild_series_from_comics(&db, None)
                .await
                .expect("rebuild again");

            let series = find_series_by_id(&series_id)
                .await
                .expect("find")
                .expect("series exists");
            let by_id: std::collections::HashMap<&str, &hentai_core::SeriesItemDto> = series
                .items
                .iter()
                .map(|i| (i.comic_id.as_str(), i))
                .collect();
            assert!((by_id.get("c3").expect("c3").sort_order - 3.0).abs() < f64::EPSILON);
            assert!(!by_id.get("c3").expect("c3").sort_order_locked);
            let ordered: Vec<&str> = series.items.iter().map(|i| i.comic_id.as_str()).collect();
            assert_eq!(ordered, vec!["c1", "c2", "c3"]);
        });
    });
}

#[test]
fn set_series_items_order_reorders_all_unlocked_and_locks_all() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None)
                .await
                .expect("rebuild");

            let series_id = hentai_core::series_id_from_folder_path("E:/lib/Series");
            set_series_items_order(
                &series_id,
                vec!["c3".to_string(), "c1".to_string(), "c2".to_string()],
            )
            .await
            .expect("set order");

            let series = find_series_by_id(&series_id)
                .await
                .expect("find")
                .expect("series exists");
            let ordered: Vec<&str> = series.items.iter().map(|i| i.comic_id.as_str()).collect();
            assert_eq!(ordered, vec!["c3", "c1", "c2"]);
            // 全为未锁基线编号 1..n。
            let by_id: std::collections::HashMap<&str, &hentai_core::SeriesItemDto> = series
                .items
                .iter()
                .map(|i| (i.comic_id.as_str(), i))
                .collect();
            assert!((by_id.get("c3").unwrap().sort_order - 1.0).abs() < f64::EPSILON);
            assert!((by_id.get("c1").unwrap().sort_order - 2.0).abs() < f64::EPSILON);
            assert!((by_id.get("c2").unwrap().sort_order - 3.0).abs() < f64::EPSILON);
            // 本次提交成员一律加锁。
            assert!(series.items.iter().all(|i| i.sort_order_locked));
        });
    });
}

#[test]
fn set_series_items_order_preserves_locked_anchor_values() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None)
                .await
                .expect("rebuild");

            let series_id = hentai_core::series_id_from_folder_path("E:/lib/Series");
            // c1 锁在 1.0，c3 锁在 3.0；c2 保持未锁。
            update_series_item_sort_order(&series_id, "c1", 1.0)
                .await
                .expect("lock c1");
            update_series_item_sort_order(&series_id, "c3", 3.0)
                .await
                .expect("lock c3");
            set_series_item_sort_order_locked(&series_id, "c2", false)
                .await
                .expect("unlock c2");

            // 新序保持 c1, c2, c3；已锁锚点数值应保留，c2 落在夹缝之间。
            set_series_items_order(
                &series_id,
                vec!["c1".to_string(), "c2".to_string(), "c3".to_string()],
            )
            .await
            .expect("set order");

            let series = find_series_by_id(&series_id)
                .await
                .expect("find")
                .expect("series exists");
            let by_id: std::collections::HashMap<&str, &hentai_core::SeriesItemDto> = series
                .items
                .iter()
                .map(|i| (i.comic_id.as_str(), i))
                .collect();
            assert!((by_id.get("c1").unwrap().sort_order - 1.0).abs() < f64::EPSILON);
            assert!((by_id.get("c3").unwrap().sort_order - 3.0).abs() < f64::EPSILON);
            let c2 = by_id.get("c2").unwrap().sort_order;
            assert!(
                c2 > 1.0 && c2 < 3.0,
                "c2 should interpolate between anchors: {c2}"
            );
            // 全部加锁。
            assert!(series.items.iter().all(|i| i.sort_order_locked));
            let ordered: Vec<&str> = series.items.iter().map(|i| i.comic_id.as_str()).collect();
            assert_eq!(ordered, vec!["c1", "c2", "c3"]);
        });
    });
}

#[test]
fn set_series_items_order_reassigns_locked_when_relative_order_changes() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = common::create_fixture_db(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("init_db");
            let db = connection().expect("connection");
            seed_three_comics(&db).await;
            rebuild_series_from_comics(&db, None)
                .await
                .expect("rebuild");

            let series_id = hentai_core::series_id_from_folder_path("E:/lib/Series");
            update_series_item_sort_order(&series_id, "c1", 1.0)
                .await
                .expect("lock c1");
            update_series_item_sort_order(&series_id, "c2", 2.0)
                .await
                .expect("lock c2");
            update_series_item_sort_order(&series_id, "c3", 3.0)
                .await
                .expect("lock c3");

            // 把已锁的 c3 拖到最前：其原值 3.0 与后续锚点冲突，需重排为严格递增。
            set_series_items_order(
                &series_id,
                vec!["c3".to_string(), "c1".to_string(), "c2".to_string()],
            )
            .await
            .expect("set order");

            let series = find_series_by_id(&series_id)
                .await
                .expect("find")
                .expect("series exists");
            let ordered: Vec<&str> = series.items.iter().map(|i| i.comic_id.as_str()).collect();
            assert_eq!(ordered, vec!["c3", "c1", "c2"]);
            let values: Vec<f64> = series.items.iter().map(|i| i.sort_order).collect();
            for pair in values.windows(2) {
                assert!(pair[1] > pair[0], "strictly increasing: {values:?}");
            }
            assert!(series.items.iter().all(|i| i.sort_order_locked));
        });
    });
}
