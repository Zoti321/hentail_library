use sea_orm::Statement;
use sea_orm_migration::prelude::*;

/// Image set trash timestamp (ADR-0072): non-null means trashed.
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        if !table_exists(manager, "image_sets").await? {
            return Ok(());
        }
        let connection = manager.get_connection();
        if !column_exists(manager, "image_sets", "deleted_at").await? {
            connection
                .execute_unprepared("ALTER TABLE image_sets ADD COLUMN deleted_at INTEGER")
                .await?;
        }
        connection
            .execute_unprepared(
                "CREATE INDEX IF NOT EXISTS idx_image_sets_deleted_at ON image_sets (deleted_at)",
            )
            .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}

async fn table_exists(manager: &SchemaManager<'_>, table: &str) -> Result<bool, DbErr> {
    let stmt = Statement::from_string(
        manager.get_database_backend(),
        format!("SELECT 1 FROM sqlite_master WHERE type='table' AND name='{table}' LIMIT 1"),
    );
    Ok(manager.get_connection().query_one(stmt).await?.is_some())
}

async fn column_exists(
    manager: &SchemaManager<'_>,
    table: &str,
    column: &str,
) -> Result<bool, DbErr> {
    let stmt = Statement::from_string(
        manager.get_database_backend(),
        format!("PRAGMA table_info({table})"),
    );
    let rows = manager.get_connection().query_all(stmt).await?;
    Ok(rows.iter().any(|row| {
        row.try_get_by_index::<String>(1)
            .is_ok_and(|name| name == column)
    }))
}
