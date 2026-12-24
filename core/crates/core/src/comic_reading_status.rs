//! Explicit personal reading intent, independent of metadata and reading progress.
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use sea_orm::{ConnectionTrait, DatabaseBackend, Statement, TransactionTrait};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ComicReadingStatus {
    WantToRead,
    Reading,
    Read,
    OnHold,
    Dropped,
}

impl ComicReadingStatus {
    #[must_use]
    pub fn as_str(self) -> &'static str {
        match self {
            Self::WantToRead => "want_to_read",
            Self::Reading => "reading",
            Self::Read => "read",
            Self::OnHold => "on_hold",
            Self::Dropped => "dropped",
        }
    }
}

/// Load the explicit choice, or None when unset.
/// # Errors
/// Returns an error when database access fails or a stored choice is invalid.
pub async fn get_comic_reading_status(
    comic_id: &str,
) -> Result<Option<ComicReadingStatus>, HentaiError> {
    let db = connection()?;
    let row = db
        .query_one(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            "SELECT status FROM comic_reading_status WHERE comic_id = ?",
            [comic_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    row.map(|row| {
        let value: String = row.try_get_by_index(0).map_err(|e| map_db_err(&e))?;
        match value.as_str() {
            "want_to_read" => Ok(ComicReadingStatus::WantToRead),
            "reading" => Ok(ComicReadingStatus::Reading),
            "read" => Ok(ComicReadingStatus::Read),
            "on_hold" => Ok(ComicReadingStatus::OnHold),
            "dropped" => Ok(ComicReadingStatus::Dropped),
            _ => Err(HentaiError::db_query_failed(
                "Invalid personal reading status",
                None,
            )),
        }
    })
    .transpose()
}

/// Set or clear a single Comic's personal reading intent without touching its progress.
/// # Errors
/// Returns an error for a missing Comic or when the transaction cannot commit.
pub async fn set_comic_reading_status(
    comic_id: &str,
    status: Option<ComicReadingStatus>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let comic = txn
        .query_one(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            "SELECT comic_id FROM comics WHERE comic_id = ?",
            [comic_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    if comic.is_none() {
        return Err(HentaiError::validation("Comic does not exist"));
    }
    let statement = match status {
        Some(status) => Statement::from_sql_and_values(DatabaseBackend::Sqlite,
            "INSERT INTO comic_reading_status (comic_id, status) VALUES (?, ?) ON CONFLICT(comic_id) DO UPDATE SET status = excluded.status",
            [comic_id.into(), status.as_str().into()]),
        None => Statement::from_sql_and_values(DatabaseBackend::Sqlite,
            "DELETE FROM comic_reading_status WHERE comic_id = ?", [comic_id.into()]),
    };
    txn.execute(statement).await.map_err(|e| map_db_err(&e))?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}
