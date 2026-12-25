//! Duration-only reading statistics, independent of catalog identity and reading progress.

use chrono::NaiveDate;
use sea_orm::{ConnectionTrait, DatabaseConnection, Statement, TransactionTrait};

use crate::comic::now_ms;
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReadingActivityStatsDto {
    pub total_duration_ms: i64,
    pub today_duration_ms: i64,
    pub today_date: Option<String>,
    pub upgrade_date: Option<String>,
}

/// A positive foreground duration measured by the Reader's monotonic clock and
/// assigned to the local calendar date on which it was observed.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReadingDurationSegmentDto {
    pub local_date: String,
    pub duration_ms: i64,
}

/// Loads the persisted lifetime and current-day snapshot without inferring reading intent.
///
/// # Errors
/// Returns an error when the database query fails.
pub async fn load_reading_activity_stats(
    db: &DatabaseConnection,
) -> Result<ReadingActivityStatsDto, HentaiError> {
    let row = db.query_one(Statement::from_string(
        db.get_database_backend(),
        "SELECT total_ms, today_ms, today_date, upgrade_date FROM reading_duration_total WHERE id = 1",
    )).await.map_err(|e| map_db_err(&e))?;
    let Some(row) = row else {
        return Ok(ReadingActivityStatsDto {
            total_duration_ms: 0,
            today_duration_ms: 0,
            today_date: None,
            upgrade_date: None,
        });
    };
    Ok(ReadingActivityStatsDto {
        total_duration_ms: row.try_get("", "total_ms").map_err(|e| map_db_err(&e))?,
        today_duration_ms: row.try_get("", "today_ms").map_err(|e| map_db_err(&e))?,
        today_date: row.try_get("", "today_date").map_err(|e| map_db_err(&e))?,
        upgrade_date: row
            .try_get("", "upgrade_date")
            .map_err(|e| map_db_err(&e))?,
    })
}

/// Watches committed reading statistics. The host refreshes its local date on
/// subscription, at midnight and when returning to the foreground.
///
/// # Errors
/// Returns an error when loading a snapshot or emitting it fails.
pub async fn watch_reading_activity_stats(
    mut emit: impl FnMut(ReadingActivityStatsDto) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let mut changes = crate::revision::subscribe();
    emit(load_reading_activity_stats(&db).await?)?;
    while changes.changed().await.is_ok() {
        emit(load_reading_activity_stats(&db).await?)?;
    }
    Ok(())
}

fn validate_local_date(value: &str) -> Result<(), HentaiError> {
    if value.len() != 10
        || NaiveDate::parse_from_str(value, "%Y-%m-%d").is_err()
        || !value.bytes().enumerate().all(|(index, byte)| {
            if index == 4 || index == 7 {
                byte == b'-'
            } else {
                byte.is_ascii_digit()
            }
        })
    {
        return Err(HentaiError::validation("local date must use YYYY-MM-DD"));
    }
    Ok(())
}

async fn ensure_singleton<C: ConnectionTrait>(
    db: &C,
    current_date: &str,
) -> Result<bool, HentaiError> {
    let result = db.execute(Statement::from_sql_and_values(
        db.get_database_backend(),
        "INSERT OR IGNORE INTO reading_duration_total (id, total_ms, updated_at_ms, today_date, today_ms) VALUES (1, 0, ?, ?, 0)",
        [now_ms().into(), current_date.into()],
    )).await.map_err(|e| map_db_err(&e))?;
    Ok(result.rows_affected() > 0)
}

/// Refreshes the local-day subtotal without requiring a reading session. A clock
/// or timezone change can move the date in either direction; it never adds time.
///
/// # Errors
/// Returns an error for an invalid date or failed transaction.
pub async fn refresh_reading_activity_date(current_date: String) -> Result<(), HentaiError> {
    validate_local_date(&current_date)?;
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let inserted = ensure_singleton(&txn, &current_date).await?;
    let result = txn.execute(Statement::from_sql_and_values(
        txn.get_database_backend(),
        "UPDATE reading_duration_total SET today_date = ?, today_ms = 0 WHERE id = 1 AND (today_date IS NULL OR today_date <> ?)",
        [current_date.clone().into(), current_date.into()],
    )).await.map_err(|e| map_db_err(&e))?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    if inserted || result.rows_affected() > 0 {
        crate::revision::notify_committed();
    }
    Ok(())
}

/// Atomically accumulates already-qualified foreground timing facts. The Reader
/// owns the ten-second session threshold; Core ignores nonpositive increments.
/// Only current-date segments contribute to today's subtotal. Other dates still
/// contribute to lifetime time, including dates observed before a clock change.
///
/// # Errors
/// Returns an error for invalid dates, arithmetic overflow or a failed transaction.
pub async fn record_reading_activity(
    segments: Vec<ReadingDurationSegmentDto>,
    current_date: String,
) -> Result<(), HentaiError> {
    validate_local_date(&current_date)?;
    let mut total_delta = 0_i64;
    let mut today_delta = 0_i64;
    for segment in segments
        .into_iter()
        .filter(|segment| segment.duration_ms > 0)
    {
        validate_local_date(&segment.local_date)?;
        total_delta = total_delta
            .checked_add(segment.duration_ms)
            .ok_or_else(|| HentaiError::validation("reading duration overflow"))?;
        if segment.local_date == current_date {
            today_delta = today_delta
                .checked_add(segment.duration_ms)
                .ok_or_else(|| HentaiError::validation("reading duration overflow"))?;
        }
    }
    if total_delta == 0 {
        return Ok(());
    }
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    ensure_singleton(&txn, &current_date).await?;
    let result = txn.execute(Statement::from_sql_and_values(
        txn.get_database_backend(),
        "UPDATE reading_duration_total SET total_ms = total_ms + ?, today_ms = CASE WHEN today_date = ? THEN today_ms + ? ELSE ? END, today_date = ?, updated_at_ms = ? WHERE id = 1 AND total_ms <= ?",
        [total_delta.into(), current_date.clone().into(), today_delta.into(), today_delta.into(), current_date.into(), now_ms().into(), (i64::MAX - total_delta).into()],
    )).await.map_err(|e| map_db_err(&e))?;
    if result.rows_affected() != 1 {
        return Err(HentaiError::validation("reading duration overflow"));
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}
