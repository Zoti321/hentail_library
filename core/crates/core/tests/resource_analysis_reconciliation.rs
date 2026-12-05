#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

mod common;

use hentai_core::library_write::try_acquire_library_write_lock;
use hentai_core::resource::{FakeResourceAccess, ResourceAccess};
use hentai_core::resource_analysis::{
    check_library_resources_with, query_reconciliation_findings, MediaObservationAccessibility,
    ReconciliationFindingKind,
};
use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

#[test]
fn unchecked_vs_checked_missing_are_distinct() {
    common::with_local_library(
        "recon_unchecked.sqlite",
        &[("present.cbz", 2), ("gone.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let before = query_reconciliation_findings(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert!(
                    before
                        .iter()
                        .all(|f| f.kind == ReconciliationFindingKind::Unchecked),
                    "before check every catalog entry is unchecked: {before:?}"
                );
                assert_eq!(before.len(), 2);

                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                fake.insert_file(format!("{root}/present.cbz"), b"zip");
                // gone.cbz intentionally absent → PathMissing after check
                check_library_resources_with(&library.library_id, Some(&fake))
                    .await
                    .unwrap();

                let after = query_reconciliation_findings(Some(&library.library_id), true)
                    .await
                    .unwrap();
                let kinds: Vec<_> = after.iter().map(|f| f.kind).collect();
                assert!(
                    !kinds.contains(&ReconciliationFindingKind::Unchecked),
                    "after check no unchecked for these comics: {after:?}"
                );
                assert!(
                    after.iter().any(|f| {
                        f.kind == ReconciliationFindingKind::MissingResource
                            && f.accessibility == Some(MediaObservationAccessibility::PathMissing)
                    }),
                    "expected checked-missing: {after:?}"
                );
            });
        },
    );
}

#[test]
fn observation_changed_when_size_differs_from_catalog_snapshot() {
    common::with_local_library(
        "recon_changed.sqlite",
        &[("book.cbz", 2)],
        |library, runtime| {
            runtime.block_on(async {
                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                fake.insert_file(format!("{root}/book.cbz"), b"zip-bytes");
                check_library_resources_with(&library.library_id, Some(&fake))
                    .await
                    .unwrap();

                let db = hentai_core::connection().unwrap();
                db.execute(Statement::from_sql_and_values(
                    DatabaseBackend::Sqlite,
                    "UPDATE media_observations
                    SET observed_size = 999999, catalog_size = 1, accessibility = 'accessible'
                    WHERE library_id = ?",
                    [library.library_id.clone().into()],
                ))
                .await
                .unwrap();

                let findings = query_reconciliation_findings(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert!(
                    findings
                        .iter()
                        .any(|f| f.kind == ReconciliationFindingKind::ObservationChanged),
                    "{findings:?}"
                );
            });
        },
    );
}

#[test]
fn inaccessible_findings_carry_accessibility_class() {
    common::with_local_library(
        "recon_denied.sqlite",
        &[("secret.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let mut fake = FakeResourceAccess::new();
                let root = library.root_path.replace('\\', "/");
                fake.insert_dir(&root);
                let path = format!("{root}/secret.cbz");
                fake.insert_file(&path, b"x");
                fake.deny_location(&path);
                check_library_resources_with(
                    &library.library_id,
                    Some(&fake as &dyn ResourceAccess),
                )
                .await
                .unwrap();

                let findings = query_reconciliation_findings(Some(&library.library_id), true)
                    .await
                    .unwrap();
                assert!(
                    findings.iter().any(|f| {
                        f.kind == ReconciliationFindingKind::Inaccessible
                            && f.accessibility
                                == Some(MediaObservationAccessibility::PermissionDenied)
                    }),
                    "{findings:?}"
                );
            });
        },
    );
}

#[test]
fn reconciliation_is_read_only_without_library_write_lock() {
    common::with_local_library(
        "recon_readonly.sqlite",
        &[("a.cbz", 1)],
        |library, runtime| {
            runtime.block_on(async {
                let db = hentai_core::connection().unwrap();
                let count_before: i64 = db
                    .query_one(Statement::from_string(
                        DatabaseBackend::Sqlite,
                        "SELECT COUNT(*) AS c FROM comics".to_owned(),
                    ))
                    .await
                    .unwrap()
                    .unwrap()
                    .try_get("", "c")
                    .unwrap();

                let _guard = try_acquire_library_write_lock().expect("hold write lock");
                let findings = query_reconciliation_findings(Some(&library.library_id), true)
                    .await
                    .expect("reconcile must not need library write lock");
                assert_ne!(findings, [] as [hentai_core::ReconciliationFindingDto; 0]);
                drop(_guard);

                let count_after: i64 = db
                    .query_one(Statement::from_string(
                        DatabaseBackend::Sqlite,
                        "SELECT COUNT(*) AS c FROM comics".to_owned(),
                    ))
                    .await
                    .unwrap()
                    .unwrap()
                    .try_get("", "c")
                    .unwrap();
                assert_eq!(count_before, count_after);
            });
        },
    );
}
