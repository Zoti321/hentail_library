use std::collections::HashMap;

use crate::db::connection;
use crate::db::map_db_err;
use crate::error::HentaiError;
use crate::image_set::sync_image_set_library;
use crate::library::{
    find_library_by_id, is_image_set_catalog, list_libraries, record_library_sync_failure,
    record_library_sync_success_in, LibraryDto,
};
use crate::probe::{prepare_snapshot, replace_snapshot_in};
use crate::reader::clear_reader_sessions;
use crate::resource::{local_access, normalize_roots, WebDavResourceAccess};
use sea_orm::TransactionTrait;

use super::candidate_plan::sync_ambiguous_candidates_for_plan;
use super::dto::{
    LibrarySyncCountsDto, SyncLibraryPhaseDto, SyncLibraryProgressDto, SyncLibraryRouteDto,
    SyncScanMode,
};
use super::handle::SyncHandle;
use super::plan::{
    build_scan_replace_plan_with_analysis, load_existing_comics_map, load_thumbnail_stats,
    ComicScanReplacePlan,
};
use super::remote::{scan_remote_lightweight, RemoteScanOutcome};
use super::scanner::{scan_roots_excluding, ScanContext, ScanItem};
use super::writer::apply_scan_replace_plan_in;
use crate::library::{set_remote_library_credentials, RemoteLibraryCredential};
use crate::library_write::with_library_write;
use crate::thumbnail::enqueue_thumbnails_low;

fn return_if_cancelled(handle: &SyncHandle, phase: &str) -> bool {
    if handle.is_cancelled() {
        tracing::debug!(phase, "sync cancelled");
        true
    } else {
        false
    }
}

fn log_sync_phase(phase: SyncLibraryPhaseDto, route: SyncLibraryRouteDto) {
    tracing::info!(?phase, ?route, "sync phase");
}

#[tracing::instrument(skip(emit, handle, credentials), err)]
/// Synchronizes the library.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn sync_library(
    handle: SyncHandle,
    scan_mode: SyncScanMode,
    sync_all: bool,
    target_library_id: Option<&str>,
    credentials: Vec<RemoteLibraryCredential>,
    emit: impl FnMut(SyncLibraryProgressDto),
) -> Result<(), HentaiError> {
    with_library_write(|| {
        sync_library_locked(
            handle,
            scan_mode,
            sync_all,
            target_library_id,
            credentials,
            emit,
        )
    })
    .await
}

async fn sync_targets(
    target_library_id: Option<&str>,
    sync_all: bool,
) -> Result<Vec<LibraryDto>, HentaiError> {
    let targets: Vec<LibraryDto> =
        if let Some(id) = target_library_id.map(str::trim).filter(|s| !s.is_empty()) {
            match find_library_by_id(id).await? {
                Some(lib) => vec![lib],
                None => Vec::new(),
            }
        } else if sync_all {
            list_libraries().await?
        } else {
            Vec::new()
        };

    for target in &targets {
        super::artifact::invalidate(&target.library_id);
    }
    Ok(targets)
}

async fn sync_library_locked(
    handle: SyncHandle,
    scan_mode: SyncScanMode,
    sync_all: bool,
    target_library_id: Option<&str>,
    credentials: Vec<RemoteLibraryCredential>,
    mut emit: impl FnMut(SyncLibraryProgressDto),
) -> Result<(), HentaiError> {
    let db = connection()?;
    set_remote_library_credentials(credentials.clone());
    let cred_map: HashMap<String, String> = credentials
        .into_iter()
        .map(|c| (c.library_id, c.password))
        .collect();

    let targets = sync_targets(target_library_id, sync_all).await?;
    if targets.is_empty() {
        sync_noop(&mut emit);
        return Ok(());
    }

    let mut last_progress: Option<SyncLibraryProgressDto> = None;
    let mut skip_warnings: Vec<String> = Vec::new();
    for (index, library) in targets.iter().enumerate() {
        if return_if_cancelled(&handle, "library_loop") {
            break;
        }
        // Announce the Active Library sync target before any slow probe or
        // remote connection. Send the remaining scope only once per target.
        let mut remaining = Some(
            targets[index + 1..]
                .iter()
                .map(|lib| lib.library_id.clone())
                .collect(),
        );
        let mut emit_for_library = |mut event: SyncLibraryProgressDto| {
            event.current_library_id = Some(library.library_id.clone());
            event.queued_library_ids = remaining.take();
            emit(event);
        };
        emit_scanning(&mut emit_for_library);
        if return_if_cancelled(&handle, "target_started") {
            break;
        }
        match sync_one_library(
            &db,
            &handle,
            library,
            scan_mode,
            cred_map.get(&library.library_id).map(String::as_str),
            &mut emit_for_library,
        )
        .await?
        {
            SyncOneOutcome::Progress(mut progress) => {
                if let Some(warning) = progress.error_message.take() {
                    skip_warnings.push(warning);
                }
                last_progress = Some(progress);
            }
            SyncOneOutcome::Skipped { warning } => {
                skip_warnings.push(warning);
            }
            SyncOneOutcome::None => {}
        }
    }
    // Emit a single Done for the whole run so Flutter stream consumers do not
    // stop after the first library when sync_all is true.
    let warning = if skip_warnings.is_empty() {
        None
    } else {
        Some(skip_warnings.join("\n"))
    };
    if let Some(mut done) = last_progress {
        done.phase = SyncLibraryPhaseDto::Done;
        done.queued_library_ids = Some(Vec::new());
        if done.error_message.is_none() {
            done.error_message = warning;
        }
        log_sync_phase(SyncLibraryPhaseDto::Done, done.route);
        emit(done);
    } else if let Some(message) = warning {
        // All targets skipped (e.g. unreachable remotes) — still Done with feedback.
        log_sync_phase(SyncLibraryPhaseDto::Done, SyncLibraryRouteDto::WithRoots);
        emit(progress(
            SyncLibraryPhaseDto::Done,
            SyncLibraryRouteDto::WithRoots,
            None,
            0,
            LibrarySyncCountsDto::default(),
            None,
            None,
            None,
            None,
            None,
            None,
            None,
            Some(message),
        ));
    } else {
        sync_noop(&mut emit);
    }
    Ok(())
}

enum SyncOneOutcome {
    Progress(SyncLibraryProgressDto),
    Skipped { warning: String },
    None,
}

fn sync_noop(emit: &mut impl FnMut(SyncLibraryProgressDto)) {
    log_sync_phase(SyncLibraryPhaseDto::Done, SyncLibraryRouteDto::NoRootsNoop);
    emit(progress(
        SyncLibraryPhaseDto::Done,
        SyncLibraryRouteDto::NoRootsNoop,
        None,
        0,
        LibrarySyncCountsDto::default(),
        None,
        None,
        None,
        None,
        None,
        None,
        None,
        None,
    ));
}

#[tracing::instrument(
    skip(emit, handle, db, library, password),
    err,
    fields(library_id = %library.library_id, root = %library.root_path, kind = %library.kind)
)]
async fn sync_one_library(
    db: &sea_orm::DatabaseConnection,
    handle: &SyncHandle,
    library: &LibraryDto,
    scan_mode: SyncScanMode,
    password: Option<&str>,
    emit: &mut impl FnMut(SyncLibraryProgressDto),
) -> Result<SyncOneOutcome, HentaiError> {
    if library.kind == "remote" {
        return sync_remote_library(db, handle, library, password, emit).await;
    }
    if is_image_set_catalog(&library.catalog_kind) {
        return Ok(map_finish_outcome(
            sync_image_set_library(db, handle, library, emit).await?,
        ));
    }

    let roots = normalize_roots(std::slice::from_ref(&library.root_path));
    if roots.is_empty() {
        return Ok(SyncOneOutcome::None);
    }
    if let Err(err) = local_access().probe_root(&library.root_path) {
        let warning = emit_local_skip(emit, &library.root_path, &err.message);
        record_library_sync_failure(&library.library_id, &warning).await?;
        return Ok(SyncOneOutcome::Skipped { warning });
    }
    let exclude_roots: Vec<String> = list_libraries()
        .await?
        .into_iter()
        .filter(|lib| lib.library_id != library.library_id)
        .map(|lib| lib.root_path)
        .collect();
    let force_full_parse = scan_mode == SyncScanMode::Full;
    let existing_by_id = load_existing_comics_map(db).await?;
    let thumbnail_stats = load_thumbnail_stats(db).await?;
    let ctx = ScanContext {
        existing_by_id,
        thumbnail_stats,
    };
    let mut scan_items = scan_roots_excluding(
        &roots,
        &exclude_roots,
        &ctx,
        handle,
        force_full_parse,
        &library.enabled_resource_format_categories,
    )?;
    for item in &mut scan_items {
        item.comic.library_id.clone_from(&library.library_id);
    }
    if !super::fingerprint::prepare_content_fingerprints(
        db,
        &library.library_id,
        local_access(),
        &mut scan_items,
        handle,
    )
    .await?
    {
        return Ok(SyncOneOutcome::None);
    }
    Ok(map_finish_outcome(
        finish_scan_write(
            db, handle, library, scan_items, /*enqueue_thumbs=*/ true, emit, None,
        )
        .await?,
    ))
}

async fn sync_remote_library(
    db: &sea_orm::DatabaseConnection,
    handle: &SyncHandle,
    library: &LibraryDto,
    password: Option<&str>,
    emit: &mut impl FnMut(SyncLibraryProgressDto),
) -> Result<SyncOneOutcome, HentaiError> {
    let Some(password) = password.filter(|p| !p.is_empty()) else {
        let warning = format!("已跳过远程库（缺少凭证）: {}", library.root_path);
        tracing::warn!(library_id = %library.library_id, "{warning}");
        emit(progress(
            SyncLibraryPhaseDto::Scanning,
            SyncLibraryRouteDto::WithRoots,
            None,
            0,
            LibrarySyncCountsDto::default(),
            None,
            None,
            None,
            None,
            None,
            None,
            None,
            Some(warning.clone()),
        ));
        record_library_sync_failure(&library.library_id, &warning).await?;
        return Ok(SyncOneOutcome::Skipped { warning });
    };

    let access =
        match WebDavResourceAccess::connect(&library.root_path, &library.username, password) {
            Ok(access) => access,
            Err(err) if err.is_remote_access_failure() => {
                let warning = emit_remote_skip(emit, &library.root_path, &err.message);
                record_library_sync_failure(&library.library_id, &warning).await?;
                return Ok(SyncOneOutcome::Skipped { warning });
            }
            Err(err) => return Err(err),
        };

    let existing_by_id = load_existing_comics_map(db).await?;
    let thumbnail_stats = load_thumbnail_stats(db).await?;
    let ctx = ScanContext {
        existing_by_id,
        thumbnail_stats,
    };
    let outcome = scan_remote_lightweight(
        &access,
        &library.root_path,
        &ctx,
        handle,
        &library.enabled_resource_format_categories,
    )?;
    let mut scan_items = match outcome {
        RemoteScanOutcome::Unreachable { message } => {
            let warning = emit_remote_skip(emit, &library.root_path, &message);
            record_library_sync_failure(&library.library_id, &warning).await?;
            return Ok(SyncOneOutcome::Skipped { warning });
        }
        RemoteScanOutcome::Cancelled => return Ok(SyncOneOutcome::None),
        RemoteScanOutcome::Scanned(items) => items,
    };
    for item in &mut scan_items {
        item.comic.library_id.clone_from(&library.library_id);
    }
    if !super::fingerprint::prepare_content_fingerprints(
        db,
        &library.library_id,
        &access,
        &mut scan_items,
        handle,
    )
    .await?
    {
        return Ok(SyncOneOutcome::None);
    }
    // ADR-0008: no thumbnail generation during remote sync.
    Ok(map_finish_outcome(
        finish_scan_write(
            db, handle, library, scan_items, /*enqueue_thumbs=*/ false, emit, None,
        )
        .await?,
    ))
}

fn map_finish_outcome(progress: Option<SyncLibraryProgressDto>) -> SyncOneOutcome {
    match progress {
        Some(progress) => SyncOneOutcome::Progress(progress),
        None => SyncOneOutcome::None,
    }
}

fn emit_scanning(emit: &mut impl FnMut(SyncLibraryProgressDto)) {
    log_sync_phase(
        SyncLibraryPhaseDto::Scanning,
        SyncLibraryRouteDto::WithRoots,
    );
    emit(progress(
        SyncLibraryPhaseDto::Scanning,
        SyncLibraryRouteDto::WithRoots,
        None,
        0,
        LibrarySyncCountsDto::default(),
        None,
        None,
        None,
        None,
        None,
        None,
        None,
        None,
    ));
}

fn emit_local_skip(
    emit: &mut impl FnMut(SyncLibraryProgressDto),
    root: &str,
    detail: &str,
) -> String {
    let message = format!("已跳过不可读的本地库 {root}: {detail}");
    tracing::warn!("{message}");
    emit(progress(
        SyncLibraryPhaseDto::Scanning,
        SyncLibraryRouteDto::WithRoots,
        None,
        0,
        LibrarySyncCountsDto::default(),
        None,
        None,
        None,
        None,
        None,
        None,
        None,
        Some(message.clone()),
    ));
    message
}

fn emit_remote_skip(
    emit: &mut impl FnMut(SyncLibraryProgressDto),
    root: &str,
    detail: &str,
) -> String {
    let message = format!("已跳过不可达的远程库 {root}: {detail}");
    tracing::warn!("{message}");
    emit(progress(
        SyncLibraryPhaseDto::Scanning,
        SyncLibraryRouteDto::WithRoots,
        None,
        0,
        LibrarySyncCountsDto::default(),
        None,
        None,
        None,
        None,
        None,
        None,
        None,
        Some(message.clone()),
    ));
    message
}

async fn require_reviewed_pairs(
    db: &sea_orm::DatabaseConnection,
    library_id: &str,
    analysis: &super::plan::ContentDigestMigrationAnalysis,
) -> Result<(), HentaiError> {
    let statuses = super::candidate_plan::load_candidate_status_map(db, library_id).await?;
    for bucket in &analysis.ambiguous_buckets {
        for from in &bucket.from_comic_ids {
            for to in &bucket.to_comic_ids {
                if !matches!(
                    statuses
                        .get(&(from.clone(), to.clone()))
                        .map(String::as_str),
                    Some("confirmed" | "rejected")
                ) {
                    return Err(HentaiError::validation("请先处理所有路径迁移候选项"));
                }
            }
        }
    }
    Ok(())
}

pub(super) async fn finish_scan_write(
    db: &sea_orm::DatabaseConnection,
    handle: &SyncHandle,
    library: &LibraryDto,
    scan_items: Vec<ScanItem>,
    enqueue_thumbs: bool,
    emit: &mut impl FnMut(SyncLibraryProgressDto),
    reviewed: Option<super::artifact::ReviewedPlan<'_>>,
) -> Result<Option<SyncLibraryProgressDto>, HentaiError> {
    finish_scan_write_with_maintenance(
        db,
        handle,
        library,
        scan_items,
        enqueue_thumbs,
        emit,
        reviewed,
        enqueue_thumbnails_low,
    )
    .await
}

#[allow(clippy::too_many_arguments)]
async fn finish_scan_write_with_maintenance<F, Fut>(
    db: &sea_orm::DatabaseConnection,
    handle: &SyncHandle,
    library: &LibraryDto,
    scan_items: Vec<ScanItem>,
    enqueue_thumbs: bool,
    emit: &mut impl FnMut(SyncLibraryProgressDto),
    reviewed: Option<super::artifact::ReviewedPlan<'_>>,
    enqueue: F,
) -> Result<Option<SyncLibraryProgressDto>, HentaiError>
where
    F: FnOnce(Vec<String>) -> Fut,
    Fut: std::future::Future<Output = Result<(), HentaiError>>,
{
    let library_id = &library.library_id;
    if return_if_cancelled(handle, "scanning") {
        return Ok(None);
    }
    let (counts, accepted_total) = emit_scan_progress(&scan_items, emit);
    if return_if_cancelled(handle, "scanning_progress") {
        return Ok(None);
    }

    log_sync_phase(
        SyncLibraryPhaseDto::WritingDb,
        SyncLibraryRouteDto::WithRoots,
    );
    emit(progress(
        SyncLibraryPhaseDto::WritingDb,
        SyncLibraryRouteDto::WithRoots,
        None,
        accepted_total,
        counts.clone(),
        None,
        None,
        None,
        None,
        None,
        None,
        None,
        None,
    ));

    let snapshot_items = scan_items.clone();
    let (plan, analysis) =
        build_scan_replace_plan_with_analysis(db, scan_items, library_id).await?;
    if return_if_cancelled(handle, "writing_db") {
        return Ok(None);
    }
    if reviewed.is_some() {
        require_reviewed_pairs(db, library_id, &analysis).await?;
        if plan.added_count == 0 && plan.removed_ids.is_empty() && plan.migrations.is_empty() {
            return Ok(None);
        }
    }
    let rows = prepare_snapshot(library_id, library, &snapshot_items, reviewed.is_some())?;
    if return_if_cancelled(handle, "snapshot_prepared") {
        return Ok(None);
    }
    if !commit_scan_replace(db, handle, library_id, &plan, &analysis, rows, reviewed).await? {
        return Ok(None);
    }
    clear_reader_sessions();
    crate::revision::notify_committed();
    let (thumb_total, maintenance_warning) =
        enqueue_thumbnail_maintenance(enqueue_thumbs, &plan, enqueue).await;

    tracing::info!(
        accepted_total,
        removed = plan.removed_ids.len(),
        added = plan.added_count,
        kept = plan.kept_count,
        migrated = plan.migrated_count,
        thumbnail_total = thumb_total,
        "library sync write complete"
    );
    Ok(Some(progress(
        SyncLibraryPhaseDto::WritingDb,
        SyncLibraryRouteDto::WithRoots,
        None,
        accepted_total,
        counts,
        Some(crate::util::usize_to_i32(plan.removed_ids.len())),
        Some(plan.added_count),
        Some(plan.kept_count),
        if plan.migrated_count > 0 {
            Some(plan.migrated_count)
        } else {
            None
        },
        if thumb_total > 0 {
            Some(thumb_total)
        } else {
            None
        },
        Some(0),
        Some(if maintenance_warning.is_some() {
            thumb_total
        } else {
            0
        }),
        maintenance_warning,
    )))
}

fn emit_scan_progress(
    scan_items: &[ScanItem],
    emit: &mut impl FnMut(SyncLibraryProgressDto),
) -> (LibrarySyncCountsDto, i32) {
    let mut counts = LibrarySyncCountsDto::default();
    let mut accepted_total = 0i32;
    for item in scan_items {
        counts.bump(&item.resource_type);
        accepted_total += 1;
        emit(progress(
            SyncLibraryPhaseDto::Scanning,
            SyncLibraryRouteDto::WithRoots,
            Some(item.path.clone()),
            accepted_total,
            counts.clone(),
            None,
            None,
            None,
            None,
            None,
            None,
            None,
            None,
        ));
    }
    (counts, accepted_total)
}

/// Returns `Ok(false)` when cancelled before commit (transaction rolled back).
async fn commit_scan_replace(
    db: &sea_orm::DatabaseConnection,
    handle: &SyncHandle,
    library_id: &str,
    plan: &ComicScanReplacePlan,
    analysis: &super::plan::ContentDigestMigrationAnalysis,
    rows: Vec<crate::entity::library_resource_snapshots::ActiveModel>,
    reviewed: Option<super::artifact::ReviewedPlan<'_>>,
) -> Result<bool, HentaiError> {
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let writes: Result<(), HentaiError> = async {
        if let Some(reviewed) = reviewed {
            reviewed.validate(&txn, library_id).await?;
        } else {
            sync_ambiguous_candidates_for_plan(&txn, library_id, analysis).await?;
        }
        apply_scan_replace_plan_in(&txn, plan, library_id).await?;
        replace_snapshot_in(&txn, library_id, rows).await?;
        record_library_sync_success_in(&txn, library_id).await?;
        if let Some(reviewed) = reviewed {
            reviewed.ensure_current(library_id)?;
        }
        Ok(())
    }
    .await;
    if let Err(error) = writes {
        txn.rollback().await.map_err(|e| map_db_err(&e))?;
        return Err(error);
    }
    if return_if_cancelled(handle, "before_commit") {
        txn.rollback().await.map_err(|e| map_db_err(&e))?;
        return Ok(false);
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    Ok(true)
}

async fn enqueue_thumbnail_maintenance<F, Fut>(
    enqueue_thumbs: bool,
    plan: &ComicScanReplacePlan,
    enqueue: F,
) -> (i32, Option<String>)
where
    F: FnOnce(Vec<String>) -> Fut,
    Fut: std::future::Future<Output = Result<(), HentaiError>>,
{
    if !enqueue_thumbs {
        return (0, None);
    }
    let thumbnail_targets = &plan.thumbnail_generation_targets;
    let thumb_total = crate::util::usize_to_i32(thumbnail_targets.len());
    if thumbnail_targets.is_empty() {
        return (thumb_total, None);
    }
    let comic_ids: Vec<String> = thumbnail_targets
        .iter()
        .map(|c| c.comic_id.clone())
        .collect();
    match enqueue(comic_ids).await {
        Ok(()) => (thumb_total, None),
        Err(error) => (
            thumb_total,
            Some(format!(
                "Sync committed; thumbnail maintenance failed: {error}"
            )),
        ),
    }
}

#[allow(clippy::too_many_arguments)]
fn progress(
    phase: SyncLibraryPhaseDto,
    route: SyncLibraryRouteDto,
    current_path: Option<String>,
    accepted_total: i32,
    counts: LibrarySyncCountsDto,
    removed_count: Option<i32>,
    added_count: Option<i32>,
    kept_count: Option<i32>,
    migrated_count: Option<i32>,
    thumbnail_total: Option<i32>,
    thumbnail_done: Option<i32>,
    thumbnail_failed_count: Option<i32>,
    error_message: Option<String>,
) -> SyncLibraryProgressDto {
    SyncLibraryProgressDto {
        current_library_id: None,
        queued_library_ids: (phase == SyncLibraryPhaseDto::Done).then(Vec::new),
        phase,
        route,
        current_path,
        accepted_total,
        counts,
        removed_count,
        added_count,
        kept_count,
        migrated_count,
        thumbnail_total,
        thumbnail_done,
        thumbnail_failed_count,
        error_message,
    }
}

#[cfg(test)]
#[path = "../../tests/common/mod.rs"]
mod test_common;

#[cfg(test)]
mod completion_tests {
    use super::*;
    #[test]
    #[cfg_attr(miri, ignore = "sqlite/FFI unavailable under miri")]
    fn maintenance_failure_reports_committed_success_and_invalidates_reader() {
        test_common::with_global_db(|| {
            let root = tempfile::tempdir().unwrap().keep();
            let library_root = root.join("library");
            let path = library_root.join("a.cbz");
            test_common::write_cbz(&path, 1);
            let runtime = tokio::runtime::Runtime::new().unwrap();
            runtime.block_on(async {
                crate::init_db_at_path(&root.join("db.sqlite"))
                    .await
                    .unwrap();
                let library = crate::create_local_library(&library_root.to_string_lossy(), None)
                    .await
                    .unwrap();
                let comic_id = crate::comic_id_from_path(&path.to_string_lossy());
                crate::reader::open_reader_with(
                    local_access(),
                    &comic_id,
                    &path.to_string_lossy(),
                    "cbz",
                )
                .unwrap();
                let old = crate::reader::ReaderPageRead::capture(&comic_id).unwrap();
                let db = connection().unwrap();
                let ctx = ScanContext {
                    existing_by_id: HashMap::new(),
                    thumbnail_stats: HashMap::new(),
                };
                let items = super::super::scanner::scan_roots(
                    &[library_root],
                    &ctx,
                    &crate::create_sync_handle(),
                    true,
                    &super::super::resource_format_category::ResourceFormatCategory::ALL,
                )
                .unwrap();
                let progress = finish_scan_write_with_maintenance(
                    &db,
                    &crate::create_sync_handle(),
                    &library,
                    items,
                    true,
                    &mut |_| {},
                    None,
                    |_| async { Err(HentaiError::validation("injected thumbnail failure")) },
                )
                .await
                .unwrap()
                .unwrap();
                assert!(progress.error_message.unwrap().contains("Sync committed"));
                assert_eq!(progress.thumbnail_failed_count, Some(1));
                assert!(crate::find_comic_by_id(&comic_id).await.unwrap().is_some());
                assert_eq!(
                    crate::probe::snapshot_row_count(&db, &library.library_id)
                        .await
                        .unwrap(),
                    1
                );
                assert!(crate::reader::load_reader_page(&old, 0).is_err());
            });
        });
    }
}
