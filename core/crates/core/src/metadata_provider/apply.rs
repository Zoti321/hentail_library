use sea_orm::TransactionTrait;

use crate::comic::repository::find_visible_comic_by_id_in;
use crate::comic::{upsert_comics, ComicDto};
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::library_write::with_library_write;
use crate::metadata_lock::merge_refresh_scan_with_existing;
use crate::resource_metadata::MetadataSnapshot;

/// Apply a Provider snapshot as scan values under Metadata field locks (ADR-0075).
///
/// Does not force-lock (unlike Metadata backup import). Physical Resource fields stay.
///
/// # Errors
/// Returns validation (missing/trashed Comic, source changed, empty page count) or DB / write-lock failures.
pub async fn apply_comic_metadata_provider(
    comic_id: &str,
    snapshot: &MetadataSnapshot,
) -> Result<(), HentaiError> {
    with_library_write(|| apply_locked(comic_id, snapshot)).await
}

async fn apply_locked(comic_id: &str, snapshot: &MetadataSnapshot) -> Result<(), HentaiError> {
    let db = connection()?;
    let existing = find_visible_comic_by_id_in(&db, comic_id)
        .await?
        .ok_or_else(|| HentaiError::validation(format!("漫画不存在: {comic_id}")))?;

    let scanned = comic_scan_from_snapshot(&existing, snapshot);

    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let current = find_visible_comic_by_id_in(&txn, comic_id)
        .await?
        .ok_or_else(|| {
            HentaiError::validation(format!("漫画已移除或移入回收站: {comic_id}"))
        })?;
    if current.path != existing.path
        || current.resource_type != existing.resource_type
        || current.library_id != existing.library_id
        || current.resource_size != existing.resource_size
    {
        return Err(HentaiError::validation(format!(
            "应用元数据期间漫画来源已改变，请重试: {comic_id}"
        )));
    }
    let merged = merge_refresh_scan_with_existing(&scanned, &current);
    let skipped = upsert_comics(&txn, std::slice::from_ref(&merged)).await?;
    if skipped.iter().any(|id| id == &merged.comic_id) {
        return Err(HentaiError::validation(format!(
            "无法应用元数据（未获得有效页数，已保留库内数据）: {comic_id}"
        )));
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

fn comic_scan_from_snapshot(existing: &ComicDto, snapshot: &MetadataSnapshot) -> ComicDto {
    let mut scanned = existing.clone();
    scanned.title.clone_from(&snapshot.title);
    scanned.description.clone_from(&snapshot.description);
    scanned.published_at = snapshot.published_at;
    scanned.content_rating = if snapshot.content_rating.is_empty() {
        "unknown".to_owned()
    } else {
        snapshot.content_rating.clone()
    };
    scanned.authors = crate::comic::author_refs_from_names(&snapshot.authors);
    scanned.tags.clone_from(&snapshot.tags);
    scanned.languages = snapshot.language.clone().into_iter().collect();
    scanned.parodies.clone_from(&snapshot.parodies);
    scanned.characters.clone_from(&snapshot.characters);
    scanned
}
