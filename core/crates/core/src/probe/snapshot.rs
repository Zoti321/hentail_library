use std::collections::HashMap;

use sea_orm::{
    ColumnTrait, ConnectionTrait, DatabaseConnection, EntityTrait, QueryFilter, Set, Statement,
    TransactionTrait,
};

use crate::db::map_db_err;
use crate::entity::{library_resource_snapshots, prelude::*};
use crate::error::HentaiError;
use crate::library::LibraryDto;
use crate::resource::read_source_stat_with;
use crate::resource::{local_access, ResourceAccess};
use crate::sync::remote::normalize_remote_location_key;
use crate::sync::scanner::ScanItem;

fn scan_item_location_key(library: &LibraryDto, item: &ScanItem) -> String {
    if library.kind == "remote" {
        normalize_remote_location_key(&item.path)
    } else {
        crate::comic_id::normalize_path_for_key(&item.path)
    }
}

/// Loads the snapshot map.
///
/// # Errors
///
/// Returns an error if the library or resource cannot be accessed.
pub async fn load_snapshot_map(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<HashMap<String, (i64, i64, String)>, HentaiError> {
    let rows = LibraryResourceSnapshots::find()
        .filter(library_resource_snapshots::Column::LibraryId.eq(library_id))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(rows
        .into_iter()
        .map(|row| {
            (
                row.location_key,
                (row.modified_ms, row.size, row.resource_type),
            )
        })
        .collect())
}

/// Rebuilds the snapshot from scan items.
///
/// # Errors
///
/// Returns an error if the library or resource cannot be accessed.
pub async fn rebuild_snapshot_from_scan_items(
    db: &DatabaseConnection,
    library_id: &str,
    library: &LibraryDto,
    scan_items: &[ScanItem],
) -> Result<(), HentaiError> {
    let rows = prepare_snapshot(library_id, library, scan_items, false)?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    replace_snapshot_in(&txn, library_id, rows).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    Ok(())
}

pub(crate) fn prepare_snapshot(
    library_id: &str,
    library: &LibraryDto,
    scan_items: &[ScanItem],
    observations_checked: bool,
) -> Result<Vec<library_resource_snapshots::ActiveModel>, HentaiError> {
    let access: &dyn ResourceAccess = local_access();
    let mut rows = Vec::new();
    for item in scan_items {
        let location_key = scan_item_location_key(library, item);
        if location_key.is_empty() {
            continue;
        }
        let (modified_ms, size) = if observations_checked {
            item.observed_stat
                .ok_or_else(|| HentaiError::validation("sync_plan_stale"))?
        } else if library.kind == "remote" {
            (item.comic.last_updated_at, item.comic.resource_size)
        } else {
            let stat = read_source_stat_with(access, &item.path, &item.resource_type)?
                .ok_or_else(|| HentaiError::validation("Sync source disappeared"))?;
            if item.observed_stat.is_some_and(|observed| observed != stat)
                || stat.1 != item.comic.resource_size
            {
                return Err(HentaiError::validation("Sync source changed; retry sync"));
            }
            stat
        };
        rows.push(library_resource_snapshots::ActiveModel {
            library_id: Set(library_id.to_string()),
            location_key: Set(location_key),
            resource_type: Set(item.resource_type.clone()),
            modified_ms: Set(modified_ms),
            size: Set(size),
        });
    }
    Ok(rows)
}

pub(crate) async fn replace_snapshot_in(
    db: &impl ConnectionTrait,
    library_id: &str,
    rows: Vec<library_resource_snapshots::ActiveModel>,
) -> Result<(), HentaiError> {
    LibraryResourceSnapshots::delete_many()
        .filter(library_resource_snapshots::Column::LibraryId.eq(library_id))
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    for row in rows {
        LibraryResourceSnapshots::insert(row)
            .exec(db)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Deletes the snapshots for library.
///
/// # Errors
///
/// Returns an error if the library or resource cannot be accessed.
pub async fn delete_snapshots_for_library<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
) -> Result<(), HentaiError> {
    LibraryResourceSnapshots::delete_many()
        .filter(library_resource_snapshots::Column::LibraryId.eq(library_id))
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Creates the row count.
///
/// # Errors
///
/// Returns an error if the library or resource cannot be accessed.
pub async fn snapshot_row_count(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<i64, HentaiError> {
    let row = db
        .query_one(Statement::from_sql_and_values(
            db.get_database_backend(),
            "SELECT COUNT(*) AS c FROM library_resource_snapshots WHERE library_id = ?",
            [sea_orm::Value::String(Some(Box::new(
                library_id.to_string(),
            )))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row
        .and_then(|r| r.try_get::<i64>("", "c").ok())
        .unwrap_or(0))
}
