#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use std::sync::atomic::{AtomicUsize, Ordering};

use hentai_core::resource::{FakeResourceAccess, ResourceAccess, ResourceStat};
use hentai_core::resource_analysis::{
    check_library_resources_with, query_media_observations, MediaObservationAccessibility,
};
use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

struct CountingAccess {
    inner: FakeResourceAccess,
    stats: AtomicUsize,
}

impl CountingAccess {
    fn new(inner: FakeResourceAccess) -> Self {
        Self {
            inner,
            stats: AtomicUsize::new(0),
        }
    }

    fn stat_calls(&self) -> usize {
        self.stats.load(Ordering::SeqCst)
    }
}

impl ResourceAccess for CountingAccess {
    fn list(
        &self,
        location: &str,
    ) -> Result<Vec<hentai_core::resource::ResourceEntry>, hentai_core::HentaiError> {
        self.inner.list(location)
    }

    fn stat(&self, location: &str) -> Result<Option<ResourceStat>, hentai_core::HentaiError> {
        self.stats.fetch_add(1, Ordering::SeqCst);
        self.inner.stat(location)
    }

    fn open_stream(
        &self,
        location: &str,
    ) -> Result<hentai_core::resource::ResourceStream, hentai_core::HentaiError> {
        self.inner.open_stream(location)
    }
}

#[test]
fn query_reads_cache_without_resource_access() {
    common::with_local_library(
        "resource_analysis_query.sqlite",
        &[("a/book.cbz", 2)],
        |library, runtime| {
            runtime.block_on(async {
                let before = query_media_observations(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert_eq!(before, [] as [hentai_core::MediaObservationDto; 0]);

                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                let comic_path = format!("{root}/a/book.cbz");
                fake.insert_file(&comic_path, b"zip");

                let counting = CountingAccess::new(fake);
                check_library_resources_with(&library.library_id, Some(&counting))
                    .await
                    .unwrap();
                assert!(counting.stat_calls() > 0);
                let calls_after_check = counting.stat_calls();

                let rows = query_media_observations(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert_eq!(rows.len(), 1);
                assert_eq!(
                    rows[0].accessibility,
                    MediaObservationAccessibility::Accessible
                );
                assert!(rows[0].last_checked_at > 0);
                assert_eq!(counting.stat_calls(), calls_after_check);
            });
        },
    );
}

#[test]
fn library_resource_snapshots_do_not_touch_media_observations() {
    common::with_local_library(
        "resource_analysis_snapshot.sqlite",
        &[("snap.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                fake.insert_file(format!("{root}/snap.cbz"), b"cbz");
                check_library_resources_with(&library.library_id, Some(&fake))
                    .await
                    .unwrap();
                let observed = query_media_observations(Some(&library.library_id), true)
                    .await
                    .unwrap();
                let checked_at = observed[0].last_checked_at;

                let db = hentai_core::connection().unwrap();
                db.execute(Statement::from_sql_and_values(
                    DatabaseBackend::Sqlite,
                    "INSERT OR REPLACE INTO library_resource_snapshots
                        (library_id, location_key, resource_type, modified_ms, size)
                        VALUES (?, ?, ?, ?, ?)",
                    [
                        library.library_id.clone().into(),
                        "snap.cbz".into(),
                        "cbz".into(),
                        999_i64.into(),
                        42_i64.into(),
                    ],
                ))
                .await
                .unwrap();

                let after = query_media_observations(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert_eq!(after[0].last_checked_at, checked_at);
            });
        },
    );
}

#[test]
fn fake_resource_access_permission_denied_is_distinct() {
    let mut fake = FakeResourceAccess::new();
    fake.insert_dir("/root");
    fake.insert_file("/root/secret.cbz", b"x");
    fake.deny_location("/root/secret.cbz");
    let err = fake.stat("/root/secret.cbz").unwrap_err();
    assert_eq!(err.code, hentai_core::HentaiErrorCode::PermissionDenied);
}

#[test]
fn empty_catalog_check_clears_stale_observations() {
    common::with_local_library(
        "resource_analysis_empty_clear.sqlite",
        &[("stale.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                fake.insert_file(format!("{root}/stale.cbz"), b"cbz");
                let first = check_library_resources_with(&library.library_id, Some(&fake))
                    .await
                    .unwrap();
                assert_eq!(first.checked_count, 1);
                assert!(first.last_checked_at > 0);
                assert_eq!(
                    query_media_observations(Some(&library.library_id), true)
                        .await
                        .unwrap()
                        .len(),
                    1
                );

                let db = hentai_core::connection().unwrap();
                db.execute(Statement::from_sql_and_values(
                    DatabaseBackend::Sqlite,
                    "UPDATE comics SET deleted_at = 1 WHERE library_id = ?",
                    [library.library_id.clone().into()],
                ))
                .await
                .unwrap();

                let second = check_library_resources_with(&library.library_id, Some(&fake))
                    .await
                    .unwrap();
                assert_eq!(second.checked_count, 0);
                assert!(second.last_checked_at > 0);

                let remaining: i64 = db
                    .query_one(Statement::from_sql_and_values(
                        DatabaseBackend::Sqlite,
                        "SELECT COUNT(*) AS n FROM media_observations WHERE library_id = ?",
                        [library.library_id.clone().into()],
                    ))
                    .await
                    .unwrap()
                    .unwrap()
                    .try_get("", "n")
                    .unwrap();
                assert_eq!(remaining, 0, "empty catalog Check must clear stale rows");
            });
        },
    );
}
