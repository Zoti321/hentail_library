//! Per-Comic final drafts. Omitted fields are untouched; an empty submitted list
//! clears that field. Preview and commit derive exactly the same net changes.

use super::{
    catalogs_in, chips_in, column, connection, execute, map_db_err, rows, ChipCatalog,
    ConnectionTrait, Deserialize, HentaiError, MetadataChip, Serialize, TransactionTrait,
};
use crate::comic::repository::find_visible_comic_by_id_in;
use crate::comic::write::{update_comic_user_meta_in, UpdateComicUserMetaDto};
use std::collections::BTreeSet;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ComicCatalogValue {
    pub catalog_id: i64,
    pub chip_ids: Vec<i64>,
    pub locked: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ComicChipSnapshot {
    pub comic_id: String,
    pub author_ids: Vec<i64>,
    pub catalogs: Vec<ComicCatalogValue>,
    pub content_rating: String,
    pub languages: Vec<String>,
    pub description: Option<String>,
    pub published_at: Option<i64>,
    pub scalar_locks: crate::ComicMetaLocks,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum ChipPublishedAtValue {
    Set(i64),
    Clear,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ComicCatalogDraft {
    pub catalog_id: i64,
    pub chip_ids: Vec<i64>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ComicChipDraft {
    pub comic_id: String,
    pub catalogs: Vec<ComicCatalogDraft>,
    pub author_ids: Option<Vec<i64>>,
    pub content_rating: Option<String>,
    pub languages: Option<Vec<String>>,
    /// Some("") explicitly clears; None leaves the field untouched.
    pub description: Option<String>,
    pub published_at: Option<ChipPublishedAtValue>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ComicCatalogDiff {
    pub catalog_id: i64,
    pub added: Vec<i64>,
    pub removed: Vec<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ComicChipDiff {
    pub before: ComicChipSnapshot,
    pub after: ComicChipSnapshot,
    pub catalogs: Vec<ComicCatalogDiff>,
    pub added_author_ids: Vec<i64>,
    pub removed_author_ids: Vec<i64>,
    pub requires_confirmation: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ComicChipPreview {
    /// Each Comic occurs at most once; unchanged Comics have no entry.
    pub changes: Vec<ComicChipDiff>,
    pub unchanged: i64,
}

async fn snapshots(
    db: &impl ConnectionTrait,
    library: &str,
    ids: &[String],
) -> Result<Vec<ComicChipSnapshot>, HentaiError> {
    if ids.is_empty() || ids.len() > crate::BULK_PATCH_MAX_IDS {
        return Err(HentaiError::validation("invalid selection size"));
    }
    if ids.iter().collect::<BTreeSet<_>>().len() != ids.len() {
        return Err(HentaiError::validation("duplicate Comic"));
    }
    let catalogs = catalogs_in(db).await?;
    let mut result = Vec::new();
    for id in ids {
        let comic = find_visible_comic_by_id_in(db, id)
            .await?
            .filter(|c| c.library_id == library)
            .ok_or_else(|| {
                HentaiError::validation("selection must contain available Comics in one Library")
            })?;
        let mut values = Vec::new();
        for catalog in &catalogs {
            let chip_ids=rows(db,"SELECT j.chip_id AS id FROM comic_chips j JOIN metadata_chips m ON m.id=j.chip_id WHERE j.comic_id=? AND m.catalog_id=? ORDER BY j.chip_id",vec![id.clone().into(),catalog.id.into()]).await?.iter().map(|r|column(r,"id")).collect::<Result<Vec<i64>,_>>()?;
            let locked = !rows(
                db,
                "SELECT 1 FROM comic_chip_locks WHERE comic_id=? AND catalog_id=?",
                vec![id.clone().into(), catalog.id.into()],
            )
            .await?
            .is_empty();
            values.push(ComicCatalogValue {
                catalog_id: catalog.id,
                chip_ids,
                locked,
            });
        }
        let author_ids = rows(
            db,
            "SELECT author_id AS id FROM comic_authors WHERE comic_id=? ORDER BY author_id",
            vec![id.clone().into()],
        )
        .await?
        .iter()
        .map(|r| column(r, "id"))
        .collect::<Result<Vec<i64>, _>>()?;
        result.push(ComicChipSnapshot {
            comic_id: id.clone(),
            author_ids,
            catalogs: values,
            content_rating: comic.content_rating,
            languages: comic.languages,
            description: comic.description,
            published_at: comic.published_at,
            scalar_locks: comic.locks,
        });
    }
    Ok(result)
}

/// Resolve the scope from a visible Comic even when invoked outside Library
/// browse. The subsequent read and write still validate every selected Comic.
/// # Errors
/// Rejects missing or recycled Comics.
pub async fn selection_library_id(comic_id: &str) -> Result<String, HentaiError> {
    let db = connection()?;
    find_visible_comic_by_id_in(&db, comic_id)
        .await?
        .map(|comic| comic.library_id)
        .ok_or_else(|| HentaiError::validation("unavailable Comic"))
}

/// Read the selected Comics' initial values, stable associations and category locks.
/// Coverage/distributions are computed from this selection, never global usage.
/// # Errors
/// Rejects cross-Library, duplicate, unavailable or oversized selections.
pub async fn read_comic_chip_selection(
    library_id: String,
    comic_ids: Vec<String>,
) -> Result<Vec<ComicChipSnapshot>, HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let result = snapshots(&txn, &library_id, &comic_ids).await?;
    txn.rollback().await.map_err(|e| map_db_err(&e))?;
    Ok(result)
}

fn difference(after: &[i64], before: &[i64]) -> Vec<i64> {
    after
        .iter()
        .copied()
        .filter(|id| !before.contains(id))
        .collect()
}

async fn derive(
    db: &impl ConnectionTrait,
    library: &str,
    baseline: &[ComicChipSnapshot],
    drafts: &[ComicChipDraft],
) -> Result<ComicChipPreview, HentaiError> {
    let ids = baseline
        .iter()
        .map(|s| s.comic_id.clone())
        .collect::<Vec<_>>();
    let current = snapshots(db, library, &ids).await?;
    if current != baseline {
        return Err(HentaiError::validation(
            "selection changed; reopen the editor",
        ));
    }
    if drafts
        .iter()
        .map(|d| &d.comic_id)
        .collect::<BTreeSet<_>>()
        .len()
        != drafts.len()
        || drafts.iter().any(|d| !ids.contains(&d.comic_id))
    {
        return Err(HentaiError::validation(
            "draft outside selection or duplicate Comic",
        ));
    }
    let catalogs = catalogs_in(db).await?;
    let chips = chips_in(db, None).await?;
    let mut preview = ComicChipPreview::default();
    for before in current {
        let mut after = before.clone();
        let mut differences = Vec::new();
        if let Some(draft) = drafts.iter().find(|d| d.comic_id == before.comic_id) {
            apply_draft(db, draft, &mut after, &catalogs, &chips, &mut differences).await?;
        }

        if before.author_ids != after.author_ids {
            after.scalar_locks.authors = true;
        }
        if before.content_rating != after.content_rating {
            after.scalar_locks.content_rating = true;
        }
        if before.languages != after.languages {
            after.scalar_locks.languages = true;
        }
        if before.description != after.description {
            after.scalar_locks.description = true;
        }
        if before.published_at != after.published_at {
            after.scalar_locks.published_at = true;
        }
        for field in &differences {
            match catalogs
                .iter()
                .find(|c| c.id == field.catalog_id)
                .and_then(|c| c.semantic.as_deref())
            {
                Some("Character") => after.scalar_locks.characters = true,
                Some("Parody") => after.scalar_locks.parodies = true,
                Some("Tag") => after.scalar_locks.tags = true,
                _ => {}
            }
        }
        if before == after {
            preview.unchanged += 1;
            continue;
        }
        let added_author_ids = difference(&after.author_ids, &before.author_ids);
        let removed_author_ids = difference(&before.author_ids, &after.author_ids);
        let requires_confirmation = differences.iter().any(|d| !d.removed.is_empty())
            || !removed_author_ids.is_empty()
            || before.description != after.description && before.description.is_some()
            || before.published_at != after.published_at && before.published_at.is_some()
            || before.languages != after.languages && !before.languages.is_empty()
            || before.content_rating != after.content_rating;
        preview.changes.push(ComicChipDiff {
            before,
            after,
            catalogs: differences,
            added_author_ids,
            removed_author_ids,
            requires_confirmation,
        });
    }
    Ok(preview)
}

/// Preview final per-Comic net changes without writing or notifying observers.
/// # Errors
/// Returns validation or database failures.
pub async fn preview_comic_chip_drafts(
    library_id: String,
    baseline: Vec<ComicChipSnapshot>,
    drafts: Vec<ComicChipDraft>,
) -> Result<ComicChipPreview, HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let result = derive(&txn, &library_id, &baseline, &drafts).await?;
    txn.rollback().await.map_err(|e| map_db_err(&e))?;
    Ok(result)
}

/// Commit the entire selection in one transaction. Only net changes are written
/// and auto-locked. Existing per-Comic best-effort bulk APIs remain unchanged.
/// # Errors
/// Invalid or stale inputs and unresolved confirmation roll back the whole batch.
pub async fn apply_comic_chip_drafts(
    library_id: String,
    baseline: Vec<ComicChipSnapshot>,
    drafts: Vec<ComicChipDraft>,
    confirmed: bool,
) -> Result<ComicChipPreview, HentaiError> {
    crate::library_write::with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let preview = derive(&txn, &library_id, &baseline, &drafts).await?;
        if !confirmed && preview.changes.iter().any(|d| d.requires_confirmation) {
            return Err(HentaiError::validation(
                "removal or replacement requires confirmation",
            ));
        }
        for diff in &preview.changes {
            let id = &diff.before.comic_id;
            let before_writeback = crate::resource_metadata::capture_before_in(&txn, id).await?;
            for field in &diff.catalogs {
                for chip in &field.removed {
                    execute(
                        &txn,
                        "DELETE FROM comic_chips WHERE comic_id=? AND chip_id=?",
                        vec![id.clone().into(), (*chip).into()],
                    )
                    .await?;
                }
                for chip in &field.added {
                    execute(
                        &txn,
                        "INSERT INTO comic_chips(comic_id,chip_id) VALUES(?,?)",
                        vec![id.clone().into(), (*chip).into()],
                    )
                    .await?;
                }
                execute(
                    &txn,
                    "INSERT OR IGNORE INTO comic_chip_locks VALUES(?,?)",
                    vec![id.clone().into(), field.catalog_id.into()],
                )
                .await?;
            }
            if diff.before.author_ids != diff.after.author_ids {
                crate::author::replace_comic_author_ids(&txn, id, &diff.after.author_ids).await?;
                execute(
                    &txn,
                    "UPDATE comic_meta SET authors_locked=1 WHERE comic_id=?",
                    vec![id.clone().into()],
                )
                .await?;
            }
            let mut meta = UpdateComicUserMetaDto::default();
            if diff.before.content_rating != diff.after.content_rating {
                meta.content_rating = Some(diff.after.content_rating.clone());
            }
            if diff.before.languages != diff.after.languages {
                meta.languages = Some(diff.after.languages.clone());
            }
            if diff.before.description != diff.after.description {
                meta.description = Some(diff.after.description.clone().unwrap_or_default());
            }
            if diff.before.published_at != diff.after.published_at {
                meta.published_at = Some(diff.after.published_at.unwrap_or(-1));
            }
            update_comic_user_meta_in(&txn, id, meta).await?;
            crate::comic::write::touch_comic(&txn, id).await?;
            crate::resource_metadata::record_change_in(&txn, id, before_writeback).await?;
            crate::search::refresh_search_docs_for_comic_ids(&txn, std::slice::from_ref(id))
                .await?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        if !preview.changes.is_empty() {
            crate::revision::notify_committed();
        }
        Ok(preview)
    })
    .await
}

async fn apply_draft(
    db: &impl ConnectionTrait,
    draft: &ComicChipDraft,
    after: &mut ComicChipSnapshot,
    catalogs: &[ChipCatalog],
    chips: &[MetadataChip],
    differences: &mut Vec<ComicCatalogDiff>,
) -> Result<(), HentaiError> {
    if draft
        .catalogs
        .iter()
        .map(|c| c.catalog_id)
        .collect::<BTreeSet<_>>()
        .len()
        != draft.catalogs.len()
    {
        return Err(HentaiError::validation("duplicate catalog draft"));
    }
    for field in &draft.catalogs {
        let catalog = catalogs
            .iter()
            .find(|c| c.id == field.catalog_id)
            .ok_or_else(|| HentaiError::validation("catalog not found"))?;
        let ids = field
            .chip_ids
            .iter()
            .copied()
            .collect::<BTreeSet<_>>()
            .into_iter()
            .collect::<Vec<_>>();
        if catalog.single_select && ids.len() > 1 {
            return Err(HentaiError::validation("single-select conflict"));
        }
        if ids.iter().any(|id| {
            !chips
                .iter()
                .any(|c| c.id == *id && c.catalog_id == catalog.id)
        }) {
            return Err(HentaiError::validation("chip does not belong to catalog"));
        }
        let target = after
            .catalogs
            .iter_mut()
            .find(|c| c.catalog_id == catalog.id)
            .ok_or_else(|| HentaiError::validation("catalog missing from snapshot"))?;
        let added = difference(&ids, &target.chip_ids);
        let removed = difference(&target.chip_ids, &ids);
        if !added.is_empty() || !removed.is_empty() {
            differences.push(ComicCatalogDiff {
                catalog_id: catalog.id,
                added,
                removed,
            });
            target.chip_ids = ids;
            target.locked = true;
        }
    }
    if let Some(ids) = &draft.author_ids {
        let ids = ids
            .iter()
            .copied()
            .collect::<BTreeSet<_>>()
            .into_iter()
            .collect::<Vec<_>>();
        for id in &ids {
            if rows(db, "SELECT id FROM authors WHERE id=?", vec![(*id).into()])
                .await?
                .is_empty()
            {
                return Err(HentaiError::validation("author not found"));
            }
        }
        after.author_ids = ids;
    }
    if let Some(rating) = &draft.content_rating {
        if rating != "safe" && rating != "r18" {
            return Err(HentaiError::validation(
                "content rating must be safe or r18",
            ));
        }
        after.content_rating.clone_from(rating);
    }
    if let Some(languages) = &draft.languages {
        if languages.len() > 1 {
            return Err(HentaiError::validation(
                "Language accepts at most one value",
            ));
        }
        after.languages = crate::comic::single_language(languages);
    }
    if let Some(description) = &draft.description {
        after.description = (!description.is_empty()).then(|| description.clone());
    }
    if let Some(published) = &draft.published_at {
        after.published_at = match published {
            ChipPublishedAtValue::Set(value) if *value >= 0 => Some(*value),
            ChipPublishedAtValue::Clear => None,
            ChipPublishedAtValue::Set(_) => {
                return Err(HentaiError::validation("invalid publication date"))
            }
        };
    }
    Ok(())
}
