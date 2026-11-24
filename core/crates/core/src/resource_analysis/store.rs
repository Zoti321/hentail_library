use sea_orm::{ConnectionTrait, DatabaseBackend, Statement, TransactionTrait};

use crate::db::{connection, map_db_err};
use crate::error::HentaiError;

use super::types::{MediaObservationAccessibility, ObservationUpsert};

pub(crate) async fn upsert_single(row: &ObservationUpsert) -> Result<(), HentaiError> {
    let db = connection()?;
    let last_error = row
        .last_error_code
        .map(|code| format!("{code:?}"));
    txn_execute_upsert(&db, row, last_error).await
}

pub(crate) async fn replace_library_observations(
    library_id: &str,
    rows: Vec<ObservationUpsert>,
) -> Result<i64, HentaiError> {
    if rows.is_empty() {
        return Ok(0);
    }
    let checked_at = rows
        .iter()
        .map(|row| row.last_checked_at)
        .max()
        .unwrap_or(0);
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    txn.execute(Statement::from_sql_and_values(
        DatabaseBackend::Sqlite,
        "DELETE FROM media_observations WHERE library_id = ?",
        [library_id.into()],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    for row in rows {
        upsert_one(&txn, &row).await?;
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    Ok(checked_at)
}

async fn upsert_one(db: &impl ConnectionTrait, row: &ObservationUpsert) -> Result<(), HentaiError> {
    let last_error = row
        .last_error_code
        .map(|code| format!("{code:?}"));
    txn_execute_upsert(db, row, last_error).await
}

async fn txn_execute_upsert(
    db: &impl ConnectionTrait,
    row: &ObservationUpsert,
    last_error_code: Option<String>,
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        DatabaseBackend::Sqlite,
        "INSERT INTO media_observations (
            resource_key, library_id, resource_kind, accessibility,
            observed_modified_ms, observed_size, catalog_modified_ms, catalog_size,
            last_checked_at, last_error_code
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        [
            row.resource_key.clone().into(),
            row.library_id.clone().into(),
            row.resource_kind.clone().into(),
            row.accessibility.as_str().into(),
            row.observed_modified_ms.into(),
            row.observed_size.into(),
            row.catalog_modified_ms.into(),
            row.catalog_size.into(),
            row.last_checked_at.into(),
            last_error_code.into(),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

pub(crate) fn parse_accessibility(raw: &str) -> Result<MediaObservationAccessibility, HentaiError> {
    MediaObservationAccessibility::parse(raw).ok_or_else(|| {
        HentaiError::validation(format!("Unknown media observation accessibility: {raw}"))
    })
}