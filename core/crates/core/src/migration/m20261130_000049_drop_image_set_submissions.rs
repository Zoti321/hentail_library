use sea_orm::{ConnectionTrait, Statement};
use sea_orm_migration::prelude::*;

/// Drops the legacy Image set submission tables and the workspace exclude column (ADR-0079).
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        let backend = manager.get_database_backend();
        conn.execute_unprepared(
            "DROP TABLE IF EXISTS image_set_submission_members;
            DROP TABLE IF EXISTS image_set_submissions;",
        )
        .await?;
        if table_has_column(conn, backend, "image_set_images", "excluded").await? {
            conn.execute_unprepared("ALTER TABLE image_set_images DROP COLUMN excluded")
                .await?;
        }
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}

async fn table_has_column<C: ConnectionTrait>(
    conn: &C,
    backend: sea_orm::DatabaseBackend,
    table: &str,
    column: &str,
) -> Result<bool, DbErr> {
    let rows = conn
        .query_all(Statement::from_string(
            backend,
            format!("PRAGMA table_info({table})"),
        ))
        .await?;
    Ok(rows.iter().any(|row| {
        row.try_get_by_index::<String>(1)
            .is_ok_and(|name| name == column)
    }))
}
