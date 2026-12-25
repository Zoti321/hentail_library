#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::{
    connection, init_db_at_path, load_reading_activity_stats, record_reading_activity,
    refresh_reading_activity_date, ReadingDurationSegmentDto,
};

fn segment(date: &str, duration_ms: i64) -> ReadingDurationSegmentDto {
    ReadingDurationSegmentDto {
        local_date: date.to_string(),
        duration_ms,
    }
}

#[test]
fn qualified_midnight_session_adds_all_time_but_only_current_date_to_today() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(root.join("activity.sqlite")).await.unwrap();
            refresh_reading_activity_date("2026-12-24".into())
                .await
                .unwrap();
            record_reading_activity(
                vec![segment("2026-12-23", 6_000), segment("2026-12-24", 6_000)],
                "2026-12-24".into(),
            )
            .await
            .unwrap();
            let stats = load_reading_activity_stats(&connection().unwrap())
                .await
                .unwrap();
            assert_eq!(stats.total_duration_ms, 12_000);
            assert_eq!(stats.today_duration_ms, 6_000);
            assert_eq!(stats.today_date.as_deref(), Some("2026-12-24"));
            assert_eq!(stats.upgrade_date, None);
        });
    });
}

#[test]
fn rollover_in_either_direction_never_changes_lifetime_and_invalid_or_empty_writes_do_not_notify() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(root.join("rollover.sqlite")).await.unwrap();
            record_reading_activity(vec![segment("2026-12-24", 15_000)], "2026-12-24".into())
                .await
                .unwrap();
            let db = connection().unwrap();
            for date in ["2026-12-25", "2026-12-23"] {
                refresh_reading_activity_date(date.into()).await.unwrap();
                let stats = load_reading_activity_stats(&db).await.unwrap();
                assert_eq!(stats.total_duration_ms, 15_000);
                assert_eq!(stats.today_duration_ms, 0);
                assert_eq!(stats.today_date.as_deref(), Some(date));
            }
            let notifications = hentai_core::revision::notify_count();
            for segments in [
                vec![],
                vec![segment("2026-12-23", 0)],
                vec![segment("2026-12-23", -12_000)],
            ] {
                record_reading_activity(segments, "2026-12-23".into())
                    .await
                    .unwrap();
            }
            refresh_reading_activity_date("2026-12-23".into())
                .await
                .unwrap();
            assert!(record_reading_activity(
                vec![segment("2026-02-30", 12_000)],
                "2026-12-23".into()
            )
            .await
            .is_err());
            assert!(refresh_reading_activity_date("2026-2-3".into())
                .await
                .is_err());
            assert_eq!(hentai_core::revision::notify_count(), notifications);
            let stats = load_reading_activity_stats(&db).await.unwrap();
            assert_eq!(stats.total_duration_ms, 15_000);
            assert_eq!(stats.today_duration_ms, 0);
        });
    });
}

#[test]
fn missing_singleton_defaults_to_zero_and_is_repaired_by_next_duration_write() {
    use sea_orm::ConnectionTrait;
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(root.join("missing.sqlite")).await.unwrap();
            let db = connection().unwrap();
            db.execute_unprepared("DELETE FROM reading_duration_total WHERE id = 1")
                .await
                .unwrap();
            let empty = load_reading_activity_stats(&db).await.unwrap();
            assert_eq!(empty.total_duration_ms, 0);
            assert_eq!(empty.today_duration_ms, 0);
            record_reading_activity(
                vec![segment("2026-12-24", 9_007_199_254_740_993)],
                "2026-12-24".into(),
            )
            .await
            .unwrap();
            let precise = load_reading_activity_stats(&db).await.unwrap();
            assert_eq!(precise.total_duration_ms, 9_007_199_254_740_993);
            assert_eq!(precise.today_duration_ms, 9_007_199_254_740_993);
            let notifications = hentai_core::revision::notify_count();
            assert!(record_reading_activity(
                vec![segment("2026-12-24", i64::MAX)],
                "2026-12-24".into()
            )
            .await
            .is_err());
            assert_eq!(load_reading_activity_stats(&db).await.unwrap(), precise);
            assert_eq!(hentai_core::revision::notify_count(), notifications);
        });
    });
}

#[test]
fn watcher_observes_atomic_total_and_today_and_failure_does_not_publish() {
    use sea_orm::ConnectionTrait;
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(root.join("watch.sqlite")).await.unwrap();
            refresh_reading_activity_date("2026-12-24".into()).await.unwrap();
            let db = connection().unwrap();
            let (sender, mut snapshots) = tokio::sync::mpsc::unbounded_channel();
            let watch = tokio::spawn(async move {
                hentai_core::watch_reading_activity_stats(|snapshot| sender.send(snapshot)
                    .map_err(|_| hentai_core::HentaiError::validation("receiver closed"))).await
            });
            let initial = tokio::time::timeout(std::time::Duration::from_secs(5), snapshots.recv()).await.unwrap().unwrap();
            assert_eq!(initial.total_duration_ms, 0);
            let notifications = hentai_core::revision::notify_count();
            let _library_write = hentai_core::try_acquire_library_write_lock().unwrap();
            record_reading_activity(vec![segment("2026-12-23", 6_000), segment("2026-12-24", 6_000)], "2026-12-24".into()).await.unwrap();
            let committed = tokio::time::timeout(std::time::Duration::from_secs(5), snapshots.recv()).await.unwrap().unwrap();
            assert_eq!(committed.total_duration_ms, 12_000);
            assert_eq!(committed.today_duration_ms, 6_000);
            assert_eq!(hentai_core::revision::notify_count(), notifications + 1);
            db.execute_unprepared("CREATE TRIGGER fail_duration BEFORE UPDATE ON reading_duration_total BEGIN SELECT RAISE(ABORT, 'duration blocked'); END").await.unwrap();
            let changes = hentai_core::revision::subscribe();
            assert!(record_reading_activity(vec![segment("2026-12-24", 3_000)], "2026-12-24".into()).await.unwrap_err().message.contains("duration blocked"));
            assert_eq!(load_reading_activity_stats(&db).await.unwrap(), committed);
            assert!(!changes.has_changed().unwrap());
            assert_eq!(hentai_core::revision::notify_count(), notifications + 1);
            assert!(matches!(snapshots.try_recv(), Err(tokio::sync::mpsc::error::TryRecvError::Empty)));
            watch.abort();
            assert!(watch.await.unwrap_err().is_cancelled());
        });
    });
}

#[test]
fn forward_upgrade_preserves_existing_milliseconds_and_progress_but_discards_automatic_marks() {
    use sea_orm::{ConnectionTrait, Database, Statement};
    use sea_orm_migration::MigratorTrait;
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let path = root.join("upgrade.sqlite");
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let old = Database::connect(format!("sqlite://{}?mode=rwc", path.to_string_lossy().replace('\\', "/"))).await.unwrap();
            let preceding = hentai_core::migration::Migrator::migrations().iter().position(|migration| migration.name() == "m20261224_000054_reading_duration_only").unwrap();
            hentai_core::migration::Migrator::up(&old, Some(u32::try_from(preceding).unwrap())).await.unwrap();
            old.execute_unprepared("UPDATE reading_duration_total SET total_ms = 9007199254740993 WHERE id = 1; INSERT INTO comics (comic_id,path,resource_type,resource_size,created_at,last_updated_at) VALUES ('old','/old.cbz','cbz',1,1,1); INSERT INTO comic_meta(comic_id,title,page_count,content_rating) VALUES('old','Old',10,'safe'); INSERT INTO comic_reading_histories(comic_id,title,last_read_time,page_index) VALUES('old','Old',CAST(strftime('%s','now') AS INTEGER)*1000,10); INSERT INTO comic_finished_marks(comic_id,finished_at_ms) VALUES('old',100); INSERT INTO comic_reading_status(comic_id,status) VALUES('old','on_hold');").await.unwrap();
            old.close().await.unwrap();
            init_db_at_path(&path).await.unwrap();
            let db = connection().unwrap();
            let upgraded = load_reading_activity_stats(&db).await.unwrap();
            assert_eq!(upgraded.total_duration_ms, 9_007_199_254_740_993);
            assert_eq!(upgraded.today_duration_ms, 0);
            assert_eq!(upgraded.upgrade_date, upgraded.today_date);
            assert!(upgraded.upgrade_date.is_some());
            assert_eq!(hentai_core::get_reading_by_comic_id("old").await.unwrap().unwrap().page_index, Some(10));
            assert_eq!(hentai_core::get_comic_reading_status("old").await.unwrap(), Some(hentai_core::ComicReadingStatus::OnHold));
            let table = db.query_one(Statement::from_string(db.get_database_backend(), "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'comic_finished_marks'")).await.unwrap();
            assert!(table.is_none());
            drop(db);
            init_db_at_path(&path).await.unwrap();
            assert_eq!(load_reading_activity_stats(&connection().unwrap()).await.unwrap(), upgraded);
            hentai_core::clear_all_reading().await.unwrap();
            assert!(hentai_core::get_reading_by_comic_id("old").await.unwrap().is_none());
            assert_eq!(load_reading_activity_stats(&connection().unwrap()).await.unwrap(), upgraded);
            assert_eq!(hentai_core::get_comic_reading_status("old").await.unwrap(), Some(hentai_core::ComicReadingStatus::OnHold));
            let next_date = chrono::NaiveDate::parse_from_str(upgraded.today_date.as_deref().unwrap(), "%Y-%m-%d").unwrap().succ_opt().unwrap().to_string();
            refresh_reading_activity_date(next_date).await.unwrap();
            let later = load_reading_activity_stats(&connection().unwrap()).await.unwrap();
            assert_ne!(later.upgrade_date, later.today_date);
            assert_eq!(later.total_duration_ms, 9_007_199_254_740_993);
        });
    });
}
