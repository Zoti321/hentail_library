use std::collections::{HashMap, HashSet};

use sea_orm::{ConnectionTrait, DatabaseConnection, EntityTrait, Statement};

use crate::comic::ComicDto;
use crate::db::map_db_err;
use crate::entity::prelude::*;
use crate::error::HentaiError;

use super::scanner::ScanItem;
use crate::path_migration::{
    detect_series_path_migration_pairs, migrated_id_sets, ComicMigrationPair, SeriesMigrationPair,
};
use crate::resource::can_generate_thumbnail;

pub struct ComicScanReplacePlan {
    pub removed_ids: Vec<String>,
    pub added_count: i32,
    pub kept_count: i32,
    pub migrated_count: i32,
    pub migrations: Vec<ComicScanMigration>,
    pub series_migrations: Vec<SeriesMigrationPair>,
    pub to_upsert: Vec<ScanItem>,
    pub(super) existing_comic_ids: HashSet<String>,
    pub thumbnail_invalidated_comic_ids: Vec<String>,
    pub thumbnail_generation_targets: Vec<ComicDto>,
}

pub struct ComicScanMigration {
    pub from_comic_id: String,
    pub scanned: ScanItem,
}

pub(crate) struct IdDiff {
    pub(crate) removed: HashSet<String>,
    pub(crate) added: HashSet<String>,
    pub(crate) kept: HashSet<String>,
}

/// Builds the scan replace plan with analysis.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn build_scan_replace_plan_with_analysis(
    db: &DatabaseConnection,
    scanned: Vec<ScanItem>,
    library_id: &str,
) -> Result<(ComicScanReplacePlan, ContentDigestMigrationAnalysis), HentaiError> {
    let unique = dedupe_scanned(scanned);
    let scanned_ids: HashSet<String> = unique.keys().cloned().collect();
    let existing = load_comics_for_library(db, library_id).await?;
    let existing_by_id: HashMap<String, ComicDto> = existing
        .into_iter()
        .map(|c| (c.comic_id.clone(), c))
        .collect();
    if unique.values().any(|item| {
        item.requires_catalog_record() && !existing_by_id.contains_key(&item.comic.comic_id)
    }) {
        return Err(HentaiError::validation("待复用漫画已移除，请重新同步"));
    }
    let existing_ids: HashSet<String> = existing_by_id.keys().cloned().collect();
    let id_diff = compute_id_diff(&existing_ids, &scanned_ids);
    let stored = super::fingerprint::load_fingerprints(db, library_id).await?;
    let mut analysis = analyze_content_digest_migrations(&id_diff, &stored, &unique);
    exclude_rejected_auto_pairs(db, library_id, &mut analysis).await?;
    let confirmed_pairs =
        load_confirmed_digest_migration_pairs(db, library_id, &id_diff, &stored, &unique).await?;
    let migration_pairs = merge_digest_migration_pairs(&analysis.auto_pairs, &confirmed_pairs);
    let (migrated_from_ids, migrated_to_ids) = migrated_id_sets(&migration_pairs);
    let migrations = build_migrations(&migration_pairs, &unique);
    let series_migrations =
        detect_series_migrations_for_library(db, library_id, &migrations).await?;
    let removed_ids: Vec<String> = id_diff
        .removed
        .difference(&migrated_from_ids)
        .cloned()
        .collect();
    let added_ids: HashSet<String> = id_diff
        .added
        .difference(&migrated_to_ids)
        .cloned()
        .collect();
    let kept_ids = &id_diff.kept;
    let mut thumbnail_invalidated = Vec::new();
    let mut to_upsert = Vec::new();
    for (id, row) in &unique {
        if migrated_to_ids.contains(id) {
            continue;
        }
        if added_ids.contains(id) {
            to_upsert.push(row.clone());
        } else if let Some(prior) = existing_by_id.get(id) {
            if prior.path != row.path || prior.resource_type != row.resource_type {
                thumbnail_invalidated.push(id.clone());
            }
            to_upsert.push(row.clone());
        }
    }
    let thumbnail_candidates: Vec<ComicDto> = to_upsert
        .iter()
        .map(|item| item.merge_with_catalog(existing_by_id.get(&item.comic.comic_id)))
        .collect::<Result<_, _>>()?;
    let remote = Libraries::find_by_id(library_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .is_some_and(|library| library.kind == "remote");
    let thumbnail_targets = if remote {
        Vec::new()
    } else {
        build_thumbnail_targets(
            db,
            library_id,
            &thumbnail_candidates,
            &unique,
            &added_ids,
            kept_ids,
            &thumbnail_invalidated.iter().cloned().collect(),
        )
        .await?
    };
    let plan = ComicScanReplacePlan {
        removed_ids,
        added_count: crate::util::usize_to_i32(added_ids.len()),
        kept_count: crate::util::usize_to_i32(kept_ids.len()),
        migrated_count: crate::util::usize_to_i32(migrations.len()),
        migrations,
        series_migrations,
        to_upsert,
        existing_comic_ids: existing_ids,
        thumbnail_invalidated_comic_ids: thumbnail_invalidated,
        thumbnail_generation_targets: thumbnail_targets,
    };
    Ok((plan, analysis))
}

/// Builds the scan replace plan.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn build_scan_replace_plan(
    db: &DatabaseConnection,
    scanned: Vec<ScanItem>,
    library_id: &str,
) -> Result<ComicScanReplacePlan, HentaiError> {
    Ok(
        build_scan_replace_plan_with_analysis(db, scanned, library_id)
            .await?
            .0,
    )
}

async fn detect_series_migrations_for_library(
    db: &DatabaseConnection,
    library_id: &str,
    comic_migrations: &[ComicScanMigration],
) -> Result<Vec<SeriesMigrationPair>, HentaiError> {
    if comic_migrations.is_empty() {
        return Ok(Vec::new());
    }
    let (members_by_series, existing_series_ids) =
        load_series_membership_for_library(db, library_id).await?;
    let from_comic_to_new_path = comic_migrations
        .iter()
        .map(|migration| {
            (
                migration.from_comic_id.clone(),
                migration.scanned.path.clone(),
            )
        })
        .collect();
    Ok(detect_series_path_migration_pairs(
        &members_by_series,
        &from_comic_to_new_path,
        &existing_series_ids,
    ))
}

async fn load_series_membership_for_library(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<(HashMap<String, Vec<String>>, HashSet<String>), HentaiError> {
    use sea_orm::ColumnTrait;
    use sea_orm::QueryFilter;
    let series_rows = Series::find()
        .filter(crate::entity::series::Column::LibraryId.eq(library_id))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let existing_series_ids: HashSet<String> =
        series_rows.iter().map(|r| r.series_id.clone()).collect();
    if existing_series_ids.is_empty() {
        return Ok((HashMap::new(), existing_series_ids));
    }
    let item_rows = SeriesItems::find()
        .filter(crate::entity::series_items::Column::SeriesId.is_in(existing_series_ids.clone()))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut members_by_series: HashMap<String, Vec<String>> = HashMap::new();
    for series_id in &existing_series_ids {
        members_by_series.entry(series_id.clone()).or_default();
    }
    for item in item_rows {
        members_by_series
            .entry(item.series_id)
            .or_default()
            .push(item.comic_id);
    }
    Ok((members_by_series, existing_series_ids))
}

pub(crate) fn dedupe_scanned(scanned: Vec<ScanItem>) -> HashMap<String, ScanItem> {
    let mut map = HashMap::new();
    for item in scanned {
        map.insert(item.comic.comic_id.clone(), item);
    }
    map
}

pub(crate) fn compute_id_diff(
    existing_ids: &HashSet<String>,
    scanned_ids: &HashSet<String>,
) -> IdDiff {
    IdDiff {
        removed: existing_ids.difference(scanned_ids).cloned().collect(),
        added: scanned_ids.difference(existing_ids).cloned().collect(),
        kept: existing_ids.intersection(scanned_ids).cloned().collect(),
    }
}

#[derive(Debug, Clone)]
pub struct DigestMigrationBucket {
    pub resource_type: String,
    pub digest: String,
    pub from_comic_ids: Vec<String>,
    pub to_comic_ids: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct ContentDigestMigrationAnalysis {
    pub auto_pairs: Vec<ComicMigrationPair>,
    pub ambiguous_buckets: Vec<DigestMigrationBucket>,
}

async fn exclude_rejected_auto_pairs(
    db: &impl ConnectionTrait,
    library_id: &str,
    analysis: &mut ContentDigestMigrationAnalysis,
) -> Result<(), HentaiError> {
    let rejected = db
        .query_all(Statement::from_sql_and_values(
            db.get_database_backend(),
            "SELECT from_comic_id, to_comic_id FROM path_migration_candidates \
             WHERE library_id = ? AND status = 'rejected'",
            [library_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .into_iter()
        .map(|row| {
            Ok((
                row.try_get::<String>("", "from_comic_id")
                    .map_err(|e| map_db_err(&e))?,
                row.try_get::<String>("", "to_comic_id")
                    .map_err(|e| map_db_err(&e))?,
            ))
        })
        .collect::<Result<HashSet<_>, HentaiError>>()?;
    // A user's rejection survives a formerly ambiguous bucket becoming 1:1.
    analysis
        .auto_pairs
        .retain(|pair| !rejected.contains(&(pair.from_comic_id.clone(), pair.to_comic_id.clone())));
    Ok(())
}

fn digest_migration_buckets(
    id_diff: &IdDiff,
    stored: &HashMap<String, super::fingerprint::StoredFingerprint>,
    unique: &HashMap<String, ScanItem>,
) -> HashMap<(String, String), (Vec<String>, Vec<String>)> {
    let mut removed_by_digest: HashMap<(String, String), Vec<String>> = HashMap::new();
    let mut added_by_digest: HashMap<(String, String), Vec<String>> = HashMap::new();
    for id in &id_diff.removed {
        if let Some(old) = stored.get(id) {
            removed_by_digest
                .entry((old.resource_type.clone(), old.digest.clone()))
                .or_default()
                .push(id.clone());
        }
    }
    for id in &id_diff.added {
        if let Some(digest) = &unique[id].content_digest {
            added_by_digest
                .entry((unique[id].resource_type.clone(), digest.clone()))
                .or_default()
                .push(id.clone());
        }
    }
    removed_by_digest
        .into_iter()
        .filter_map(|(key, from)| {
            let to = added_by_digest.get(&key)?;
            (!from.is_empty() && !to.is_empty()).then_some((key, (from, to.clone())))
        })
        .collect()
}

pub(crate) fn analyze_content_digest_migrations(
    id_diff: &IdDiff,
    stored: &HashMap<String, super::fingerprint::StoredFingerprint>,
    unique: &HashMap<String, ScanItem>,
) -> ContentDigestMigrationAnalysis {
    let buckets = digest_migration_buckets(id_diff, stored, unique);
    let mut auto_pairs = Vec::new();
    let mut ambiguous_buckets = Vec::new();
    for ((resource_type, digest), (from, to)) in buckets {
        if from.len() == 1 && to.len() == 1 {
            auto_pairs.push(ComicMigrationPair {
                from_comic_id: from[0].clone(),
                to_comic_id: to[0].clone(),
            });
        } else {
            ambiguous_buckets.push(DigestMigrationBucket {
                resource_type,
                digest,
                from_comic_ids: from,
                to_comic_ids: to,
            });
        }
    }
    ContentDigestMigrationAnalysis {
        auto_pairs,
        ambiguous_buckets,
    }
}

fn merge_digest_migration_pairs(
    auto_pairs: &[ComicMigrationPair],
    confirmed: &[ComicMigrationPair],
) -> Vec<ComicMigrationPair> {
    use std::collections::HashSet;

    let mut pairs = Vec::new();
    let mut used_from = HashSet::new();
    let mut used_to = HashSet::new();
    // Auto 1:1 first; confirmed fills remaining from/to without double-claiming a target.
    for pair in auto_pairs.iter().chain(confirmed.iter()) {
        if used_from.contains(&pair.from_comic_id) || used_to.contains(&pair.to_comic_id) {
            continue;
        }
        used_from.insert(pair.from_comic_id.clone());
        used_to.insert(pair.to_comic_id.clone());
        pairs.push(pair.clone());
    }
    pairs
}

async fn load_confirmed_digest_migration_pairs(
    db: &DatabaseConnection,
    library_id: &str,
    id_diff: &IdDiff,
    stored: &HashMap<String, super::fingerprint::StoredFingerprint>,
    unique: &HashMap<String, ScanItem>,
) -> Result<Vec<ComicMigrationPair>, HentaiError> {
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT from_comic_id, to_comic_id FROM path_migration_candidates
             WHERE library_id = ? AND status = 'confirmed'",
            [library_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut pairs = Vec::new();
    for row in rows {
        let from: String = row
            .try_get("", "from_comic_id")
            .map_err(|e| map_db_err(&e))?;
        let to: String = row.try_get("", "to_comic_id").map_err(|e| map_db_err(&e))?;
        if !id_diff.removed.contains(&from) || !id_diff.added.contains(&to) {
            continue;
        }
        let Some(old) = stored.get(&from) else {
            continue;
        };
        let Some(digest) = unique
            .get(&to)
            .and_then(|item| item.content_digest.as_ref())
        else {
            continue;
        };
        if old.resource_type != unique[&to].resource_type || old.digest != *digest {
            continue;
        }
        pairs.push(ComicMigrationPair {
            from_comic_id: from,
            to_comic_id: to,
        });
    }
    Ok(pairs)
}

fn build_migrations(
    pairs: &[ComicMigrationPair],
    scanned_by_id: &HashMap<String, ScanItem>,
) -> Vec<ComicScanMigration> {
    pairs
        .iter()
        .filter_map(|pair| {
            let scanned = scanned_by_id.get(&pair.to_comic_id)?;
            Some(ComicScanMigration {
                from_comic_id: pair.from_comic_id.clone(),
                scanned: scanned.clone(),
            })
        })
        .collect()
}

async fn load_all_comics(db: &DatabaseConnection) -> Result<Vec<ComicDto>, HentaiError> {
    use crate::comic::repository::load_comics_ordered;
    let rows = Comics::find().all(db).await.map_err(|e| map_db_err(&e))?;
    let ids: Vec<String> = rows.into_iter().map(|r| r.comic_id).collect();
    load_comics_ordered(db, ids).await
}

async fn load_comics_for_library(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<Vec<ComicDto>, HentaiError> {
    use crate::comic::repository::load_comics_ordered;
    use sea_orm::ColumnTrait;
    use sea_orm::QueryFilter;
    let rows = Comics::find()
        .filter(crate::entity::comics::Column::LibraryId.eq(library_id))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let ids: Vec<String> = rows.into_iter().map(|r| r.comic_id).collect();
    load_comics_ordered(db, ids).await
}

async fn build_thumbnail_targets(
    db: &DatabaseConnection,
    library_id: &str,
    to_upsert: &[ComicDto],
    scanned: &HashMap<String, ScanItem>,
    added_ids: &HashSet<String>,
    kept_ids: &HashSet<String>,
    invalidated_ids: &HashSet<String>,
) -> Result<Vec<ComicDto>, HentaiError> {
    use crate::entity::{comic_thumbnails::Column, comics};
    use sea_orm::{ColumnTrait, QueryFilter, QuerySelect, QueryTrait};
    // Reuse scan observations. Loading this projection once avoids per-Comic file and SQL
    // access during review and while the Library writer commits a reviewed plan.
    let rows: Vec<(String, bool, Option<i64>, Option<i64>)> = ComicThumbnails::find()
        .select_only()
        .columns([
            Column::ComicId,
            Column::IsUserSet,
            Column::SourceModifiedMs,
            Column::SourceSize,
        ])
        .filter(
            Column::ComicId.in_subquery(
                Comics::find()
                    .select_only()
                    .column(comics::Column::ComicId)
                    .filter(comics::Column::LibraryId.eq(library_id))
                    .into_query(),
            ),
        )
        .into_tuple()
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let cached: HashMap<_, _> = rows
        .into_iter()
        .map(|(id, user, time, size)| (id, (user, time.zip(size))))
        .collect();
    let mut targets = Vec::new();
    for comic in to_upsert {
        if !can_generate_thumbnail(&comic.resource_type) {
            continue;
        }
        let id = &comic.comic_id;
        if added_ids.contains(id) || invalidated_ids.contains(id) {
            targets.push(comic.clone());
            continue;
        }
        if !kept_ids.contains(id) {
            continue;
        }
        let needs_generation = if let Some(stat) = scanned[id].observed_stat {
            !matches!(cached.get(id), Some((true, _)))
                && cached.get(id).and_then(|(_, s)| *s) != Some(stat)
        } else {
            needs_thumbnail_generation(db, comic).await?
        };
        if needs_generation {
            targets.push(comic.clone());
        }
    }
    Ok(targets)
}

async fn needs_thumbnail_generation(
    db: &DatabaseConnection,
    comic: &ComicDto,
) -> Result<bool, HentaiError> {
    crate::thumbnail::thumbnail_needs_generation(db, comic).await
}

/// Fingerprint index for sync planning — never `SELECT` the thumbnail BLOB.
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn load_thumbnail_stats(
    db: &DatabaseConnection,
) -> Result<HashMap<String, (i64, i64)>, HentaiError> {
    use crate::entity::comic_thumbnails;
    use sea_orm::QuerySelect;

    let rows: Vec<(String, Option<i64>, Option<i64>)> = ComicThumbnails::find()
        .select_only()
        .column(comic_thumbnails::Column::ComicId)
        .column(comic_thumbnails::Column::SourceModifiedMs)
        .column(comic_thumbnails::Column::SourceSize)
        .into_tuple()
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut map = HashMap::new();
    for (comic_id, ms, size) in rows {
        if let (Some(ms), Some(size)) = (ms, size) {
            map.insert(comic_id, (ms, size));
        }
    }
    Ok(map)
}

/// Loads the existing comics map.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn load_existing_comics_map(
    db: &DatabaseConnection,
) -> Result<HashMap<String, ComicDto>, HentaiError> {
    let comics = load_all_comics(db).await?;
    Ok(comics
        .into_iter()
        .map(|c| (c.comic_id.clone(), c))
        .collect())
}

/// Loads the saved paths.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn load_saved_paths(db: &DatabaseConnection) -> Result<Vec<String>, HentaiError> {
    let rows = Libraries::find()
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(rows.into_iter().map(|r| r.root_path).collect())
}

/// Counts the comic IDs for library.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub async fn count_comic_ids_for_library(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<i64, HentaiError> {
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT COUNT(*) FROM comics WHERE library_id = ?",
            [sea_orm::Value::String(Some(Box::new(
                library_id.to_string(),
            )))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::db_query_failed("count comics 无结果", None))?;
    row.try_get_by_index::<i64>(0)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn merge_digest_pairs_rejects_duplicate_targets() {
        let auto = vec![ComicMigrationPair {
            from_comic_id: "a".into(),
            to_comic_id: "x".into(),
        }];
        let confirmed = vec![
            ComicMigrationPair {
                from_comic_id: "b".into(),
                to_comic_id: "x".into(), // conflicts with auto target
            },
            ComicMigrationPair {
                from_comic_id: "c".into(),
                to_comic_id: "y".into(),
            },
            ComicMigrationPair {
                from_comic_id: "d".into(),
                to_comic_id: "y".into(), // conflicts with prior confirmed target
            },
        ];
        let merged = merge_digest_migration_pairs(&auto, &confirmed);
        assert_eq!(
            merged,
            vec![
                ComicMigrationPair {
                    from_comic_id: "a".into(),
                    to_comic_id: "x".into(),
                },
                ComicMigrationPair {
                    from_comic_id: "c".into(),
                    to_comic_id: "y".into(),
                },
            ]
        );
    }
}
