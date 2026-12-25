use std::path::{Path, PathBuf};
use std::sync::{OnceLock, RwLock};

use sea_orm::{ConnectOptions, ConnectionTrait, Database, DatabaseConnection, DbErr, Statement};
use sea_orm_migration::MigratorTrait;

use crate::error::{HentaiError, HentaiErrorCode};
use crate::migration::Migrator;

#[derive(Debug, Clone)]
pub struct DbConfig {
    pub db_file_path: PathBuf,
}

static DB_CONFIG: OnceLock<RwLock<Option<DbConfig>>> = OnceLock::new();
static DB_CONN: OnceLock<RwLock<Option<DatabaseConnection>>> = OnceLock::new();

fn db_config_slot() -> &'static RwLock<Option<DbConfig>> {
    DB_CONFIG.get_or_init(|| RwLock::new(None))
}

fn db_conn_slot() -> &'static RwLock<Option<DatabaseConnection>> {
    DB_CONN.get_or_init(|| RwLock::new(None))
}

/// Initializes the db.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub fn init_db(app_data_dir: &str, db_file_name: &str) -> Result<(), HentaiError> {
    crate::runtime::block_on(init_db_async(app_data_dir, db_file_name))
}

pub fn shutdown_db() {
    crate::runtime::block_on(shutdown_db_async());
}

pub async fn shutdown_db_async() {
    let main_conn = {
        let Ok(mut guard) = db_conn_slot().write() else {
            return;
        };
        guard.take()
    };
    if let Some(conn) = main_conn {
        let _ = conn.close().await;
    }

    if let Ok(mut guard) = db_config_slot().write() {
        *guard = None;
    }
}

#[tracing::instrument(err, fields(app_data_dir, db_file_name))]
/// Initializes the database async.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn init_db_async(app_data_dir: &str, db_file_name: &str) -> Result<(), HentaiError> {
    let app_data_dir = app_data_dir.trim();
    let db_file_name = db_file_name.trim();
    tracing::info!(app_data_dir, db_file_name, "init_db");
    if app_data_dir.is_empty() {
        return Err(HentaiError::validation("app_data_dir 不能为空"));
    }
    if db_file_name.is_empty() {
        return Err(HentaiError::validation("db_file_name 不能为空"));
    }

    let file_name = if db_file_name.ends_with(".sqlite") {
        db_file_name.to_string()
    } else {
        format!("{db_file_name}.sqlite")
    };

    let db_file_path = PathBuf::from(app_data_dir).join(file_name);
    tracing::debug!(path = %db_file_path.display(), "opening database connection");
    let conn = open_connection(&db_file_path).await.map_err(|err| {
        tracing::error!(path = %db_file_path.display(), error = %err, "database connection failed");
        map_db_err(&err)
    })?;

    {
        let mut guard = db_config_slot()
            .write()
            .map_err(|_| HentaiError::db_init_failed("DB 状态锁失败", None))?;
        *guard = Some(DbConfig {
            db_file_path: db_file_path.clone(),
        });
    }
    {
        let mut guard = db_conn_slot()
            .write()
            .map_err(|_| HentaiError::db_init_failed("DB 状态锁失败", None))?;
        *guard = Some(conn);
    }
    tracing::info!(path = %db_file_path.display(), "database initialized");
    crate::image_cache::spawn_startup_maintenance();
    Ok(())
}

/// Performs the config.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub fn db_config() -> Result<DbConfig, HentaiError> {
    let guard = db_config_slot()
        .read()
        .map_err(|_| HentaiError::db_init_failed("DB 状态锁失败", None))?;
    guard.clone().ok_or_else(|| HentaiError {
        code: HentaiErrorCode::DbInitFailed,
        message: "init_db 尚未调用".to_string(),
        context: None,
    })
}

/// Performs the requested operation.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub fn connection() -> Result<DatabaseConnection, HentaiError> {
    let guard = db_conn_slot()
        .read()
        .map_err(|_| HentaiError::db_init_failed("DB 状态锁失败", None))?;
    guard.clone().ok_or_else(|| HentaiError {
        code: HentaiErrorCode::DbInitFailed,
        message: "init_db 尚未调用".to_string(),
        context: None,
    })
}

/// 测试专用：打开任意 SQLite 文件并登记连接。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn init_db_at_path(db_file_path: impl AsRef<Path>) -> Result<(), HentaiError> {
    let db_file_path = db_file_path.as_ref().to_path_buf();
    let conn = open_connection(&db_file_path)
        .await
        .map_err(|e| map_db_err(&e))?;
    {
        let mut guard = db_config_slot()
            .write()
            .map_err(|_| HentaiError::db_init_failed("DB 状态锁失败", None))?;
        *guard = Some(DbConfig {
            db_file_path: db_file_path.clone(),
        });
    }
    {
        let mut guard = db_conn_slot()
            .write()
            .map_err(|_| HentaiError::db_init_failed("DB 状态锁失败", None))?;
        *guard = Some(conn);
    }
    Ok(())
}

#[tracing::instrument(err, skip(db_file_path))]
async fn open_connection(db_file_path: &Path) -> Result<DatabaseConnection, DbErr> {
    if let Err(err) = crate::db_snapshot::maybe_snapshot_before_migration(db_file_path).await {
        tracing::error!(
            path = %db_file_path.display(),
            error = %err,
            "internal db snapshot pre-check failed; continuing migration"
        );
    }
    let mut options = ConnectOptions::new(format!(
        "sqlite://{}?mode=rwc",
        db_file_path.to_string_lossy().replace('\\', "/")
    ));
    options
        .max_connections(5)
        .min_connections(1)
        .sqlx_logging(false);
    let conn = Database::connect(options).await?;
    conn.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "PRAGMA foreign_keys = ON".to_string(),
    ))
    .await?;
    tracing::debug!("checking legacy migration seed");
    let existing_catalog = table_exists(&conn, "comics").await?;
    seed_drift_v2_if_needed(&conn).await?;
    tracing::debug!("applying database migrations");
    Migrator::up(&conn, None).await?;
    if !existing_catalog {
        conn.execute_unprepared(
            "UPDATE reading_duration_total SET upgrade_date = NULL WHERE id = 1",
        )
        .await?;
    }
    // Reopening reports never resumes OCR or metadata writes after process interruption.
    conn.execute_unprepared(
        "UPDATE publication_date_tasks SET state='Interrupted' WHERE state='Running'",
    )
    .await?;
    conn.execute_unprepared("UPDATE publication_date_attempts SET queued=0 WHERE result IS NULL AND task_id IN (SELECT task_id FROM publication_date_tasks WHERE state='Interrupted')").await?;
    Ok(conn)
}

async fn seed_drift_v2_if_needed(conn: &DatabaseConnection) -> Result<(), DbErr> {
    if !table_exists(conn, "comics").await? {
        return Ok(());
    }
    conn.execute(Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        "CREATE TABLE IF NOT EXISTS seaql_migrations (
            version VARCHAR(255) PRIMARY KEY,
            applied_at BIGINT NOT NULL
        )"
        .to_string(),
    ))
    .await?;
    let count = conn
        .query_one(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT COUNT(*) AS c FROM seaql_migrations".to_string(),
        ))
        .await?
        .and_then(|row| row.try_get_by_index::<i64>(0).ok())
        .unwrap_or(0);
    if count == 0 {
        conn.execute(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "INSERT INTO seaql_migrations (version, applied_at) VALUES ('m20240630_000002_drift_v2_seed', {})",
                chrono_like_unix_ms()
            ),
        ))
        .await?;
    }
    Ok(())
}

fn chrono_like_unix_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| crate::util::milliseconds_to_i64(d.as_millis()))
}

async fn table_exists(conn: &DatabaseConnection, table: &str) -> Result<bool, DbErr> {
    let stmt = Statement::from_string(
        sea_orm::DatabaseBackend::Sqlite,
        format!("SELECT 1 FROM sqlite_master WHERE type='table' AND name='{table}' LIMIT 1"),
    );
    Ok(conn.query_one(stmt).await?.is_some())
}

#[must_use]
pub fn map_db_err(err: &DbErr) -> HentaiError {
    let message = err.to_string();
    if message_looks_like_sqlite_busy(&message) {
        tracing::warn!(
            error = %message,
            sqlite_contention = "locked_or_busy",
            "DbQueryFailed classified as SQLite locked/busy (evidence only; no pool/WAL redesign)"
        );
    }
    HentaiError {
        code: HentaiErrorCode::DbQueryFailed,
        message,
        context: None,
    }
}

/// True when a SQLite error string suggests lock contention (`database is locked` / busy).
#[must_use]
pub fn message_looks_like_sqlite_busy(message: &str) -> bool {
    let lower = message.to_ascii_lowercase();
    lower.contains("database is locked")
        || lower.contains("database is busy")
        || lower.contains("sqlite_busy")
        || lower.contains("sqlite_locked")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn classifies_locked_and_busy_messages() {
        assert!(message_looks_like_sqlite_busy("database is locked"));
        assert!(message_looks_like_sqlite_busy("Error: SQLITE_BUSY"));
        assert!(!message_looks_like_sqlite_busy("no such table: comics"));
    }
}
