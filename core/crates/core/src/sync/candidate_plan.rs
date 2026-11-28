//! Public dry-run plan read model and ambiguous path-migration gate (ADR-0073).

use std::collections::{HashMap, HashSet};

use sea_orm::{ConnectionTrait, DatabaseConnection, Statement};

use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::library::{find_library_by_id, is_image_set_catalog, list_libraries, LibraryDto};
use crate::library_write::with_library_write;
use crate::path_migration::ComicMigrationPair;
use crate::resource::{local_access, normalize_roots, WebDavResourceAccess};
use crate::comic::now_ms;

use super::dto::SyncScanMode;
use super::fingerprint;
use super::handle::{create_sync_handle, SyncHandle};
use super::plan::{
    build_scan_replace_plan_with_analysis, dedupe_scanned, load_existing_comics_map,
    ContentDigestMigrationAnalysis, DigestMigrationBucket, ComicScanReplacePlan,
};
use super::remote::{scan_remote_lightweight, RemoteScanOutcome};
use super::scanner::{scan_roots_excluding, ScanContext, ScanItem};

#[derive(Debug, Clone)]
pub struct SyncPlanComicRefDto {
    pub comic_id: String,
    pub path: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanMigrationDto {
    pub from_comic_id: String,
    pub to_comic_id: String,
    pub from_path: String,
    pub to_path: String,
    pub resource_type: String,
    pub digest: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanAmbiguousPairDto {
    pub from_comic_id: String,
    pub to_comic_id: String,
    pub from_path: String,
    pub to_path: String,
    pub status: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanAmbiguousDto {
    pub resource_type: String,
    pub digest: String,
    pub pairs: Vec<SyncPlanAmbiguousPairDto>,
}

#[derive(Debug, Clone)]
pub struct LibrarySyncCandidatePlanDto {
    pub library_id: String,
    pub adds: Vec<SyncPlanComicRefDto>,
    pub removes: Vec<SyncPlanComicRefDto>,
    pub eligible_migrations: Vec<SyncPlanMigrationDto>,
    pub ambiguous_migrations: Vec<SyncPlanAmbiguousDto>,
    pub confirmed_migrations: Vec<SyncPlanMigrationDto>,
}

/// Probe → fingerprint → plan without catalog commit; refreshes pending ambiguous rows.
///
/// # Errors
/// Returns validation (missing/non-Comic library) or DB / write-lock / scan failures.
pub async fn preview_library_sync_plan(
    library_id: &str,
) -> Result<LibrarySyncCandidatePlanDto, HentaiError> {
    with_library_write(|| preview_library_sync_plan_locked(library_id)).await
}

async fn preview_library_sync_plan_locked(
    library_id: &str,
) -> Result<LibrarySyncCandidatePlanDto, HentaiError> {
    let db = connection()?;
    let Some(library) = find_library_by_id(library_id).await? else {
        return Err(HentaiError::validation("库不存在"));
    };
    if is_image_set_catalog(&library.catalog_kind) {
        return Err(HentaiError::validation("仅漫画库支持同步候选计划"));
    }
    let handle = create_sync_handle();
    let scan_items = scan_comic_library_items(&db, &library, SyncScanMode::Incremental, &handle, None).await?;
    let (plan, analysis) =
        build_scan_replace_plan_with_analysis(&db, scan_items.clone(), library_id).await?;
    let unique = dedupe_scanned(scan_items);
    sync_ambiguous_candidate_rows(&db, library_id, &analysis.ambiguous_buckets).await?;
    let existing_by_id = load_existing_comics_map(&db).await?;
    build_candidate_plan_dto(
        library_id,
        &plan,
        &analysis,
        &unique,
        &existing_by_id,
        &db,
    )
    .await
}

/// Mark an ambiguous path-migration candidate as confirmed (perfect matching).
///
/// # Errors
/// Returns validation when the row is missing or another confirmed pair claims the same from/to.
pub async fn confirm_path_migration(
    library_id: &str,
    from_comic_id: &str,
    to_comic_id: &str,
) -> Result<(), HentaiError> {
    with_library_write(|| {
        set_path_migration_candidate_status(library_id, from_comic_id, to_comic_id, "confirmed")
    })
    .await
}

/// Mark an ambiguous path-migration candidate as rejected.
///
/// # Errors
/// Returns validation when the candidate row is missing, or DB / write-lock failures.
pub async fn reject_path_migration(
    library_id: &str,
    from_comic_id: &str,
    to_comic_id: &str,
) -> Result<(), HentaiError> {
    with_library_write(|| {
        set_path_migration_candidate_status(library_id, from_comic_id, to_comic_id, "rejected")
    })
    .await
}

/// Refreshes ambiguous pending rows during sync commit (catalog writes stay in [`super::writer`]).
pub(crate) async fn sync_ambiguous_candidates_for_plan(
    db: &impl ConnectionTrait,
    library_id: &str,
    analysis: &ContentDigestMigrationAnalysis,
) -> Result<(), HentaiError> {
    sync_ambiguous_candidate_rows(db, library_id, &analysis.ambiguous_buckets).await
}

async fn set_path_migration_candidate_status(
    library_id: &str,
    from_comic_id: &str,
    to_comic_id: &str,
    status: &str,
) -> Result<(), HentaiError> {
    let db = connection()?;
    if status == "confirmed" {
        // Perfect matching: one from and one to among confirmed rows (ADR-0073).
        let conflict = db
            .query_one(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "SELECT 1 AS hit FROM path_migration_candidates
                 WHERE library_id = ? AND status = 'confirmed'
                   AND (from_comic_id = ? OR to_comic_id = ?)
                   AND NOT (from_comic_id = ? AND to_comic_id = ?)
                 LIMIT 1",
                [
                    library_id.into(),
                    from_comic_id.into(),
                    to_comic_id.into(),
                    from_comic_id.into(),
                    to_comic_id.into(),
                ],
            ))
            .await
            .map_err(|e| map_db_err(&e))?;
        if conflict.is_some() {
            return Err(HentaiError::validation(
                "已有确认的路径迁移占用了同一源或目标漫画",
            ));
        }
    }
    let updated = db
        .execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "UPDATE path_migration_candidates
             SET status = ?, updated_at = ?
             WHERE library_id = ? AND from_comic_id = ? AND to_comic_id = ?",
            [
                status.into(),
                now_ms().into(),
                library_id.into(),
                from_comic_id.into(),
                to_comic_id.into(),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .rows_affected();
    if updated == 0 {
        return Err(HentaiError::validation("路径迁移候选项不存在"));
    }
    Ok(())
}

pub(crate) async fn scan_comic_library_items(
    db: &DatabaseConnection,
    library: &LibraryDto,
    scan_mode: SyncScanMode,
    handle: &SyncHandle,
    password: Option<&str>,
) -> Result<Vec<ScanItem>, HentaiError> {
    if library.kind == "remote" {
        let password = password
            .filter(|p| !p.is_empty())
            .ok_or_else(|| HentaiError::validation("远程库需要凭证"))?;
        let access = WebDavResourceAccess::connect(&library.root_path, &library.username, password)?;
        let existing_by_id = load_existing_comics_map(db).await?;
        let thumbnail_stats = super::plan::load_thumbnail_stats(db).await?;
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
                return Err(HentaiError::validation(message));
            }
            RemoteScanOutcome::Cancelled => return Err(HentaiError::validation("扫描已取消")),
            RemoteScanOutcome::Scanned(items) => items,
        };
        for item in &mut scan_items {
            item.comic.library_id.clone_from(&library.library_id);
        }
        if !fingerprint::prepare_content_fingerprints(
            db,
            &library.library_id,
            &access,
            &mut scan_items,
            handle,
        )
        .await?
        {
            return Err(HentaiError::validation("扫描已取消"));
        }
        return Ok(scan_items);
    }

    let roots = normalize_roots(std::slice::from_ref(&library.root_path));
    if roots.is_empty() {
        return Ok(Vec::new());
    }
    local_access()
        .probe_root(&library.root_path)
        .map_err(|err| HentaiError::validation(err.message))?;
    let exclude_roots: Vec<String> = list_libraries()
        .await?
        .into_iter()
        .filter(|lib| lib.library_id != library.library_id)
        .map(|lib| lib.root_path)
        .collect();
    let force_full_parse = scan_mode == SyncScanMode::Full;
    let existing_by_id = load_existing_comics_map(db).await?;
    let thumbnail_stats = super::plan::load_thumbnail_stats(db).await?;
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
    if !fingerprint::prepare_content_fingerprints(
        db,
        &library.library_id,
        local_access(),
        &mut scan_items,
        handle,
    )
    .await?
    {
        return Err(HentaiError::validation("扫描已取消"));
    }
    Ok(scan_items)
}

async fn sync_ambiguous_candidate_rows(
    db: &impl ConnectionTrait,
    library_id: &str,
    buckets: &[DigestMigrationBucket],
) -> Result<(), HentaiError> {
    let mut current_pairs: HashSet<(String, String)> = HashSet::new();
    let now = now_ms();
    for bucket in buckets {
        for from in &bucket.from_comic_ids {
            for to in &bucket.to_comic_ids {
                current_pairs.insert((from.clone(), to.clone()));
                let existing = db
                    .query_one(Statement::from_sql_and_values(
                        db.get_database_backend(),
                        "SELECT status FROM path_migration_candidates
                         WHERE library_id = ? AND from_comic_id = ? AND to_comic_id = ?",
                        [
                            library_id.into(),
                            from.clone().into(),
                            to.clone().into(),
                        ],
                    ))
                    .await
                    .map_err(|e| map_db_err(&e))?;
                if let Some(row) = existing {
                    let status: String = row
                        .try_get("", "status")
                        .map_err(|e| map_db_err(&e))?;
                    if status != "pending" {
                        continue;
                    }
                    db.execute(Statement::from_sql_and_values(
                        db.get_database_backend(),
                        "UPDATE path_migration_candidates
                         SET resource_type = ?, digest = ?, updated_at = ?
                         WHERE library_id = ? AND from_comic_id = ? AND to_comic_id = ?",
                        [
                            bucket.resource_type.clone().into(),
                            bucket.digest.clone().into(),
                            now.into(),
                            library_id.into(),
                            from.clone().into(),
                            to.clone().into(),
                        ],
                    ))
                    .await
                    .map_err(|e| map_db_err(&e))?;
                } else {
                    db.execute(Statement::from_sql_and_values(
                        db.get_database_backend(),
                        "INSERT INTO path_migration_candidates
                         (library_id, resource_type, digest, from_comic_id, to_comic_id, status, updated_at)
                         VALUES (?, ?, ?, ?, ?, 'pending', ?)",
                        [
                            library_id.into(),
                            bucket.resource_type.clone().into(),
                            bucket.digest.clone().into(),
                            from.clone().into(),
                            to.clone().into(),
                            now.into(),
                        ],
                    ))
                    .await
                    .map_err(|e| map_db_err(&e))?;
                }
            }
        }
    }
    let rows = db
        .query_all(Statement::from_sql_and_values(
            db.get_database_backend(),
            "SELECT from_comic_id, to_comic_id FROM path_migration_candidates
             WHERE library_id = ? AND status = 'pending'",
            [library_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    for row in rows {
        let from: String = row
            .try_get("", "from_comic_id")
            .map_err(|e| map_db_err(&e))?;
        let to: String = row
            .try_get("", "to_comic_id")
            .map_err(|e| map_db_err(&e))?;
        if !current_pairs.contains(&(from.clone(), to.clone())) {
            db.execute(Statement::from_sql_and_values(
                db.get_database_backend(),
                "DELETE FROM path_migration_candidates
                 WHERE library_id = ? AND from_comic_id = ? AND to_comic_id = ? AND status = 'pending'",
                [library_id.into(), from.into(), to.into()],
            ))
            .await
            .map_err(|e| map_db_err(&e))?;
        }
    }
    Ok(())
}

async fn build_candidate_plan_dto(
    library_id: &str,
    plan: &ComicScanReplacePlan,
    analysis: &ContentDigestMigrationAnalysis,
    unique: &HashMap<String, ScanItem>,
    existing_by_id: &HashMap<String, crate::comic::ComicDto>,
    db: &DatabaseConnection,
) -> Result<LibrarySyncCandidatePlanDto, HentaiError> {
    let migrated_to: HashSet<String> = plan
        .migrations
        .iter()
        .map(|m| m.scanned.comic.comic_id.clone())
        .collect();

    let removes: Vec<SyncPlanComicRefDto> = plan
        .removed_ids
        .iter()
        .filter_map(|id| {
            existing_by_id.get(id).map(|c| SyncPlanComicRefDto {
                comic_id: id.clone(),
                path: c.path.clone(),
            })
        })
        .collect();

    let adds: Vec<SyncPlanComicRefDto> = unique
        .values()
        .filter(|item| {
            !plan.existing_comic_ids.contains(&item.comic.comic_id)
                && !migrated_to.contains(&item.comic.comic_id)
        })
        .map(|item| SyncPlanComicRefDto {
            comic_id: item.comic.comic_id.clone(),
            path: item.path.clone(),
        })
        .collect();

    let stored = fingerprint::load_fingerprints(db, library_id).await?;
    let eligible_migrations = analysis
        .auto_pairs
        .iter()
        .filter_map(|pair| migration_dto(pair, unique, existing_by_id, &stored))
        .collect();

    let confirmed_rows = load_candidate_rows(db, library_id, Some("confirmed")).await?;
    let confirmed_migrations: Vec<SyncPlanMigrationDto> = confirmed_rows
        .iter()
        .filter(|row| {
            plan.migrations.iter().any(|m| {
                m.from_comic_id == row.from_comic_id
                    && m.scanned.comic.comic_id == row.to_comic_id
            })
        })
        .filter_map(|row| {
            migration_dto(
                &ComicMigrationPair {
                    from_comic_id: row.from_comic_id.clone(),
                    to_comic_id: row.to_comic_id.clone(),
                },
                unique,
                existing_by_id,
                &stored,
            )
        })
        .collect();

    let status_by_pair = load_candidate_status_map(db, library_id).await?;
    let ambiguous_migrations =
        ambiguous_plan_dtos(&analysis.ambiguous_buckets, &status_by_pair, unique, existing_by_id);

    Ok(LibrarySyncCandidatePlanDto {
        library_id: library_id.to_string(),
        adds,
        removes,
        eligible_migrations,
        ambiguous_migrations,
        confirmed_migrations,
    })
}

fn ambiguous_plan_dtos(
    buckets: &[DigestMigrationBucket],
    status_by_pair: &HashMap<(String, String), String>,
    unique: &HashMap<String, ScanItem>,
    existing_by_id: &HashMap<String, crate::comic::ComicDto>,
) -> Vec<SyncPlanAmbiguousDto> {
    buckets
        .iter()
        .map(|bucket| {
            let mut pairs = Vec::new();
            for from in &bucket.from_comic_ids {
                for to in &bucket.to_comic_ids {
                    let status = status_by_pair
                        .get(&(from.clone(), to.clone()))
                        .cloned()
                        .unwrap_or_else(|| "pending".to_string());
                    pairs.push(SyncPlanAmbiguousPairDto {
                        from_comic_id: from.clone(),
                        to_comic_id: to.clone(),
                        from_path: existing_by_id
                            .get(from)
                            .map_or_else(String::new, |c| c.path.clone()),
                        to_path: unique
                            .get(to)
                            .map_or_else(String::new, |item| item.path.clone()),
                        status,
                    });
                }
            }
            SyncPlanAmbiguousDto {
                resource_type: bucket.resource_type.clone(),
                digest: bucket.digest.clone(),
                pairs,
            }
        })
        .collect()
}

fn migration_dto(
    pair: &ComicMigrationPair,
    unique: &HashMap<String, ScanItem>,
    existing_by_id: &HashMap<String, crate::comic::ComicDto>,
    stored: &HashMap<String, fingerprint::StoredFingerprint>,
) -> Option<SyncPlanMigrationDto> {
    let from_path = existing_by_id.get(&pair.from_comic_id)?.path.clone();
    let to_item = unique.get(&pair.to_comic_id)?;
    let digest = to_item
        .content_digest
        .clone()
        .or_else(|| stored.get(&pair.from_comic_id).map(|fp| fp.digest.clone()))?;
    Some(SyncPlanMigrationDto {
        from_comic_id: pair.from_comic_id.clone(),
        to_comic_id: pair.to_comic_id.clone(),
        from_path,
        to_path: to_item.path.clone(),
        resource_type: to_item.resource_type.clone(),
        digest,
    })
}

struct CandidateRow {
    from_comic_id: String,
    to_comic_id: String,
    status: String,
}

async fn load_candidate_rows(
    db: &DatabaseConnection,
    library_id: &str,
    status: Option<&str>,
) -> Result<Vec<CandidateRow>, HentaiError> {
    let (sql, values): (&str, Vec<sea_orm::Value>) = match status {
        Some(status) => (
            "SELECT from_comic_id, to_comic_id, status FROM path_migration_candidates
             WHERE library_id = ? AND status = ?",
            vec![library_id.into(), status.into()],
        ),
        None => (
            "SELECT from_comic_id, to_comic_id, status FROM path_migration_candidates
             WHERE library_id = ?",
            vec![library_id.into()],
        ),
    };
    db.query_all(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        sql,
        values,
    ))
    .await
    .map_err(|e| map_db_err(&e))?
    .into_iter()
    .map(|row| {
        Ok(CandidateRow {
            from_comic_id: row
                .try_get("", "from_comic_id")
                .map_err(|e| map_db_err(&e))?,
            to_comic_id: row
                .try_get("", "to_comic_id")
                .map_err(|e| map_db_err(&e))?,
            status: row.try_get("", "status").map_err(|e| map_db_err(&e))?,
        })
    })
    .collect()
}

async fn load_candidate_status_map(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<HashMap<(String, String), String>, HentaiError> {
    let rows = load_candidate_rows(db, library_id, None).await?;
    Ok(rows
        .into_iter()
        .map(|row| ((row.from_comic_id, row.to_comic_id), row.status))
        .collect())
}
