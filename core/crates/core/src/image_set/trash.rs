//! Image set trash → Image set purge (ADR-0072).

use std::collections::{HashMap, HashSet};
use std::path::Path;

use sea_orm::{
    ConnectionTrait, DatabaseConnection, EntityTrait, Statement, TransactionTrait, Value,
};

use crate::comic::pagination::paginate;
use crate::comic_id::normalize_path_for_key;
use crate::db::{connection, map_db_err};
use crate::entity::image_sets;
use crate::error::HentaiError;
use crate::library_write::{begin_library_write_txn, with_library_write};
use crate::{now_ms, PageRequestDto};

const MAX_ERROR_SAMPLES: usize = 5;
const ID_BATCH_SIZE: usize = 500;
const KIND_REMOTE: &str = "remote";

#[derive(Debug, Clone, Default)]
pub struct ImageSetPurgeResultDto {
    pub succeeded: i32,
    pub failed: i32,
    pub error_samples: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct TrashedImageSetDto {
    pub image_set_id: String,
    pub library_id: String,
    pub relative_path: String,
    pub name: String,
    pub image_count: i32,
    pub created_at: i64,
    pub deleted_at: i64,
    pub library_name: String,
    /// `local` / `remote`.
    pub library_kind: String,
}

#[derive(Debug, Clone)]
pub struct PagedTrashedImageSetResultDto {
    pub items: Vec<TrashedImageSetDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct TrashedImageSetCountsDto {
    pub total: i64,
    pub local: i64,
    pub remote: i64,
}

struct PurgeTarget {
    image_set_id: String,
    relative_path: String,
    library_kind: String,
    library_root_path: String,
    deleted_at: Option<i64>,
}

/// Image set trash: mark deleted; catalog children and on-disk folder stay.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn trash_image_sets(image_set_ids: Vec<String>) -> Result<(), HentaiError> {
    let ids = dedupe_ids(image_set_ids);
    if ids.is_empty() {
        return Ok(());
    }
    let write = begin_library_write_txn().await?;
    let deleted_at = now_ms();
    for chunk in ids.chunks(ID_BATCH_SIZE) {
        let (placeholders, mut values) = id_placeholders(chunk);
        values.insert(0, Value::BigInt(Some(deleted_at)));
        write
            .txn()
            .execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "UPDATE image_sets SET deleted_at = ? \
                     WHERE image_set_id IN ({placeholders}) AND deleted_at IS NULL"
                ),
                values,
            ))
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    write.commit().await?;
    crate::revision::notify_committed();
    Ok(())
}

/// Image set restore: clear trash timestamp.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn restore_image_sets(image_set_ids: Vec<String>) -> Result<(), HentaiError> {
    let ids = dedupe_ids(image_set_ids);
    if ids.is_empty() {
        return Ok(());
    }
    let write = begin_library_write_txn().await?;
    for chunk in ids.chunks(ID_BATCH_SIZE) {
        let (placeholders, values) = id_placeholders(chunk);
        write
            .txn()
            .execute(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                format!("UPDATE image_sets SET deleted_at = NULL WHERE image_set_id IN ({placeholders})"),
                values,
            ))
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    write.commit().await?;
    crate::revision::notify_committed();
    Ok(())
}

/// Image set purge: Local deletes the set directory then clears the row; Remote clears only.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn purge_image_sets(
    image_set_ids: Vec<String>,
) -> Result<ImageSetPurgeResultDto, HentaiError> {
    let ids = dedupe_ids(image_set_ids);
    if ids.is_empty() {
        return Ok(ImageSetPurgeResultDto::default());
    }
    with_library_write(|| purge_image_sets_locked(ids)).await
}

async fn purge_image_sets_locked(ids: Vec<String>) -> Result<ImageSetPurgeResultDto, HentaiError> {
    let mut result = ImageSetPurgeResultDto::default();
    let db = connection()?;
    let targets = load_purge_targets(&db, &ids).await?;
    for id in &ids {
        let outcome = match targets.get(id) {
            None => Err(HentaiError::validation(format!("图集不存在：{id}"))),
            Some(target) if target.deleted_at.is_none() => Err(HentaiError::validation(format!(
                "图集未处于「已删除」，已拒绝永久删除：{id}"
            ))),
            Some(target) => purge_one(&db, target).await,
        };
        match outcome {
            Ok(()) => result.succeeded += 1,
            Err(error) => {
                result.failed += 1;
                push_error_sample(&mut result, error.message);
            }
        }
    }
    Ok(result)
}

fn push_error_sample(result: &mut ImageSetPurgeResultDto, message: String) {
    if result.error_samples.len() < MAX_ERROR_SAMPLES {
        result.error_samples.push(message);
    }
}

async fn purge_one(db: &DatabaseConnection, target: &PurgeTarget) -> Result<(), HentaiError> {
    maybe_delete_local_set_dir(target)?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    image_sets::Entity::delete_by_id(target.image_set_id.clone())
        .exec(&txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

/// Trashed Image sets across all libraries, newest first.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_trashed_image_sets_page(
    request: PageRequestDto,
) -> Result<PagedTrashedImageSetResultDto, HentaiError> {
    let db = connection()?;
    let total_count = count_trashed_image_sets().await?.total;
    let window = paginate(&request, total_count);
    let page = window.page;
    let page_size = window.page_size;
    let offset = window.offset;
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT s.image_set_id, s.library_id, s.relative_path, s.name, s.created_at, \
             s.deleted_at, l.name, l.kind, \
             (SELECT COUNT(*) FROM image_set_images i WHERE i.image_set_id = s.image_set_id) AS image_count \
             FROM image_sets s \
             INNER JOIN libraries l ON l.library_id = s.library_id \
             WHERE s.deleted_at IS NOT NULL \
             ORDER BY s.deleted_at DESC, s.image_set_id ASC \
             LIMIT ? OFFSET ?",
            [
                Value::BigInt(Some(i64::from(page_size))),
                Value::BigInt(Some(offset)),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut items = Vec::with_capacity(rows.len());
    for row in rows {
        items.push(TrashedImageSetDto {
            image_set_id: row_string(&row, 0)?,
            library_id: row_string(&row, 1)?,
            relative_path: row_string(&row, 2)?,
            name: row_string(&row, 3)?,
            created_at: row
                .try_get_by_index::<i64>(4)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?,
            deleted_at: row
                .try_get_by_index::<i64>(5)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?,
            library_name: row_string(&row, 6)?,
            library_kind: row_string(&row, 7)?,
            image_count: row
                .try_get_by_index::<i32>(8)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?,
        });
    }
    Ok(PagedTrashedImageSetResultDto {
        items,
        total_count,
        page,
        page_size,
    })
}

/// Counts the trashed image sets.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn count_trashed_image_sets() -> Result<TrashedImageSetCountsDto, HentaiError> {
    let db = connection()?;
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT COUNT(*), COALESCE(SUM(CASE WHEN l.kind = ? THEN 1 ELSE 0 END), 0) \
             FROM image_sets s \
             INNER JOIN libraries l ON l.library_id = s.library_id \
             WHERE s.deleted_at IS NOT NULL",
            [Value::String(Some(Box::new(KIND_REMOTE.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::db_query_failed("image set trash count 无结果", None))?;
    let total = row
        .try_get_by_index::<i64>(0)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
    let remote = row
        .try_get_by_index::<i64>(1)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
    Ok(TrashedImageSetCountsDto {
        total,
        local: total - remote,
        remote,
    })
}

/// Read session guard: trashed sets cannot open.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn is_image_set_trashed(image_set_id: &str) -> Result<bool, HentaiError> {
    let db = connection()?;
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT 1 FROM image_sets WHERE image_set_id = ? AND deleted_at IS NOT NULL",
            [Value::String(Some(Box::new(image_set_id.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.is_some())
}

async fn load_purge_targets<C: ConnectionTrait>(
    db: &C,
    image_set_ids: &[String],
) -> Result<HashMap<String, PurgeTarget>, HentaiError> {
    let mut targets = HashMap::with_capacity(image_set_ids.len());
    for chunk in image_set_ids.chunks(ID_BATCH_SIZE) {
        let (placeholders, values) = id_placeholders(chunk);
        let rows = db
            .query_all(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                format!(
                    "SELECT s.image_set_id, s.relative_path, l.kind, l.root_path, s.deleted_at \
                     FROM image_sets s \
                     INNER JOIN libraries l ON l.library_id = s.library_id \
                     WHERE s.image_set_id IN ({placeholders})"
                ),
                values,
            ))
            .await
            .map_err(|e| map_db_err(&e))?;
        for row in &rows {
            let target = PurgeTarget {
                image_set_id: row_string(row, 0)?,
                relative_path: row_string(row, 1)?,
                library_kind: row_string(row, 2)?,
                library_root_path: row_string(row, 3)?,
                deleted_at: row
                    .try_get_by_index::<Option<i64>>(4)
                    .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?,
            };
            targets.insert(target.image_set_id.clone(), target);
        }
    }
    Ok(targets)
}

fn maybe_delete_local_set_dir(target: &PurgeTarget) -> Result<(), HentaiError> {
    if target.library_kind == KIND_REMOTE {
        return Ok(());
    }
    ensure_set_within_library_root(target)?;
    let path = set_dir_path(target);
    if !path.exists() {
        return Ok(());
    }
    std::fs::remove_dir_all(&path).map_err(|error| {
        HentaiError::validation(format!(
            "无法删除磁盘图集目录，仍保留在「已删除」中：{}（{error}）",
            path.display()
        ))
    })
}

fn set_dir_path(target: &PurgeTarget) -> std::path::PathBuf {
    let root = target.library_root_path.trim_end_matches(['/', '\\']);
    Path::new(root).join(&target.relative_path)
}

fn ensure_set_within_library_root(target: &PurgeTarget) -> Result<(), HentaiError> {
    let normalized_root = normalize_path_for_key(&target.library_root_path);
    let normalized_path = normalize_path_for_key(&set_dir_path(target).to_string_lossy());
    if normalized_root.is_empty() || normalized_path.is_empty() {
        return Err(HentaiError::validation(format!(
            "图集路径异常，已取消永久删除：{}",
            target.image_set_id
        )));
    }
    if normalized_path == normalized_root
        || !normalized_path.starts_with(&format!("{normalized_root}/"))
    {
        return Err(HentaiError::validation(format!(
            "图集目录不在所属 Library root 下，已取消永久删除：{}",
            target.relative_path
        )));
    }
    Ok(())
}

fn dedupe_ids(image_set_ids: Vec<String>) -> Vec<String> {
    let mut seen = HashSet::new();
    image_set_ids
        .into_iter()
        .map(|id| id.trim().to_string())
        .filter(|id| !id.is_empty() && seen.insert(id.clone()))
        .collect()
}

fn id_placeholders(ids: &[String]) -> (String, Vec<Value>) {
    let placeholders = ids.iter().map(|_| "?").collect::<Vec<_>>().join(",");
    let values = ids
        .iter()
        .map(|id| Value::String(Some(Box::new(id.clone()))))
        .collect();
    (placeholders, values)
}

fn row_string(row: &sea_orm::QueryResult, index: usize) -> Result<String, HentaiError> {
    row.try_get_by_index::<String>(index)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}
