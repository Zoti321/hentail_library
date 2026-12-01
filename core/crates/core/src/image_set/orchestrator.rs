use std::collections::HashMap;

use sea_orm::{ColumnTrait, DatabaseConnection, EntityTrait, QueryFilter, TransactionTrait};

use crate::comic::now_ms;
use crate::db::map_db_err;
use crate::entity::{image_set_images, image_sets, unclassified_resources};
use crate::error::HentaiError;
use crate::library::{record_library_sync_failure, record_library_sync_success_in, LibraryDto};
use crate::resource::local_access;
use crate::sync::{
    LibrarySyncCountsDto, SyncHandle, SyncLibraryPhaseDto, SyncLibraryProgressDto,
    SyncLibraryRouteDto,
};

use super::dimensions::enrich_insert_dimensions;
use super::discovery::observe_library;
use super::fingerprint::{
    load_set_fingerprints, prepare_image_set_content_fingerprints, store_set_fingerprint,
    SetDigestObs,
};
use super::ids::image_set_id;
use super::plan::{plan_image_set_sync, ImageSetPlan, PriorCatalog};
use super::writer::apply_image_set_plan;

/// Manual Image set sync for one Image set library.
///
/// `Ok(None)` means cancelled with nothing written. An unreadable root returns a warning-only
/// progress and records the failure, leaving every record untouched.
pub(crate) async fn sync_image_set_library(
    db: &DatabaseConnection,
    handle: &SyncHandle,
    library: &LibraryDto,
    emit: &mut impl FnMut(SyncLibraryProgressDto),
) -> Result<Option<SyncLibraryProgressDto>, HentaiError> {
    let library_id = library.library_id.as_str();
    let root = library.root_path.as_str();
    if let Err(err) = local_access().probe_root(root) {
        let warning = format!("已跳过不可读的图集库 {root}: {}", err.message);
        tracing::warn!("{warning}");
        record_library_sync_failure(library_id, &warning).await?;
        return Ok(Some(progress(
            SyncLibraryPhaseDto::Scanning,
            0,
            Some(warning),
        )));
    }
    emit(progress(SyncLibraryPhaseDto::Scanning, 0, None));

    let prior = load_prior(db, library_id).await?;
    let Some(obs) = observe_library(root, handle)? else {
        return Ok(None);
    };
    emit(progress(SyncLibraryPhaseDto::Scanning, 0, None));
    let Some(digest_by_rel) = prepare_image_set_content_fingerprints(
        db,
        library_id,
        root,
        &obs.sets,
        handle,
    )
    .await?
    else {
        return Ok(None);
    };
    let stored = load_set_fingerprints(db, library_id).await?;
    let mut plan = plan_image_set_sync(
        library_id,
        &obs,
        &prior,
        now_ms(),
        &digest_by_rel,
        &stored,
    );
    enrich_insert_dimensions(root, &mut plan.images_insert);
    emit(progress(SyncLibraryPhaseDto::WritingDb, 0, None));

    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let writes: Result<(), HentaiError> = async {
        apply_image_set_plan(&txn, library_id, &plan).await?;
        super::auto_catalog_unowned_images(&txn, library_id).await?;
        record_library_sync_success_in(&txn, library_id).await?;
        Ok(())
    }
    .await;
    if let Err(error) = writes {
        txn.rollback().await.map_err(|e| map_db_err(&e))?;
        return Err(error);
    }
    if handle.is_cancelled() {
        txn.rollback().await.map_err(|e| map_db_err(&e))?;
        return Ok(None);
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    persist_set_fingerprints(db, library_id, &obs, &digest_by_rel).await?;
    crate::revision::notify_committed();

    let cover_targets = super::cover::list_image_set_cover_targets(library_id).await?;
    let image_thumb_targets =
        super::image_thumb::list_image_set_image_thumb_targets(library_id).await?;
    let thumbnail_total =
        crate::util::usize_to_i32(cover_targets.len().saturating_add(image_thumb_targets.len()));
    if !cover_targets.is_empty() {
        let jobs = cover_targets
            .into_iter()
            .map(|image_set_id| (library_id.to_string(), image_set_id))
            .collect();
        let _ = super::cover::enqueue_image_set_covers_low(jobs).await;
    }
    if !image_thumb_targets.is_empty() {
        let jobs = image_thumb_targets
            .into_iter()
            .map(|image_set_image_id| (library_id.to_string(), image_set_image_id))
            .collect();
        let _ = super::image_thumb::enqueue_image_set_image_thumbs_low(jobs).await;
    }

    tracing::info!(
        migrated = plan.migrated_count,
        added = plan.images_insert.len(),
        removed = plan.images_delete.len(),
        unclassified_upsert = plan.unclassified_insert.len(),
        unclassified_removed = plan.unclassified_delete.len(),
        warnings = plan.warnings.len(),
        thumbnail_total,
        "image set sync write complete"
    );
    let mut done = success_progress(&plan);
    done.thumbnail_total = Some(thumbnail_total);
    done.thumbnail_done = Some(0);
    done.thumbnail_failed_count = Some(0);
    Ok(Some(done))
}

async fn load_prior(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<PriorCatalog, HentaiError> {
    Ok(PriorCatalog {
        sets: image_sets::Entity::find()
            .filter(image_sets::Column::LibraryId.eq(library_id))
            .all(db)
            .await
            .map_err(|e| map_db_err(&e))?,
        images: image_set_images::Entity::find()
            .filter(image_set_images::Column::LibraryId.eq(library_id))
            .all(db)
            .await
            .map_err(|e| map_db_err(&e))?,
        unclassified: unclassified_resources::Entity::find()
            .filter(unclassified_resources::Column::LibraryId.eq(library_id))
            .all(db)
            .await
            .map_err(|e| map_db_err(&e))?,
    })
}

async fn persist_set_fingerprints(
    db: &DatabaseConnection,
    library_id: &str,
    obs: &super::discovery::LibraryObs,
    digest_by_rel: &HashMap<String, SetDigestObs>,
) -> Result<(), HentaiError> {
    for set in &obs.sets {
        if !set.complete {
            continue;
        }
        let Some(observed) = digest_by_rel.get(&set.relative_path) else {
            continue;
        };
        let id = image_set_id(library_id, &set.relative_path);
        store_set_fingerprint(db, &id, observed).await?;
    }
    Ok(())
}

fn success_progress(plan: &ImageSetPlan) -> SyncLibraryProgressDto {
    let mut done = progress(
        SyncLibraryPhaseDto::WritingDb,
        crate::util::usize_to_i32(plan.kept_count)
            + crate::util::usize_to_i32(plan.images_insert.len()),
        (!plan.warnings.is_empty()).then(|| plan.warnings.join("\n")),
    );
    done.added_count = Some(crate::util::usize_to_i32(plan.images_insert.len()));
    done.removed_count = Some(crate::util::usize_to_i32(plan.images_delete.len()));
    done.kept_count = Some(crate::util::usize_to_i32(plan.kept_count));
    done.migrated_count = Some(crate::util::usize_to_i32(plan.migrated_count));
    done
}

fn progress(
    phase: SyncLibraryPhaseDto,
    accepted_total: i32,
    error_message: Option<String>,
) -> SyncLibraryProgressDto {
    SyncLibraryProgressDto {
        phase,
        route: SyncLibraryRouteDto::WithRoots,
        current_path: None,
        accepted_total,
        counts: LibrarySyncCountsDto::default(),
        removed_count: None,
        added_count: None,
        kept_count: None,
        migrated_count: None,
        thumbnail_total: None,
        thumbnail_done: None,
        thumbnail_failed_count: None,
        error_message,
    }
}
