use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager.get_connection().execute_unprepared(
            "CREATE TABLE IF NOT EXISTS media_observations (
                resource_key TEXT PRIMARY KEY NOT NULL,
                library_id TEXT NOT NULL REFERENCES libraries(library_id) ON DELETE CASCADE ON UPDATE CASCADE,
                resource_kind TEXT NOT NULL,
                accessibility TEXT NOT NULL,
                observed_modified_ms INTEGER,
                observed_size INTEGER,
                catalog_modified_ms INTEGER,
                catalog_size INTEGER,
                last_checked_at INTEGER NOT NULL,
                last_error_code TEXT
            );
            CREATE INDEX IF NOT EXISTS media_observations_library_id ON media_observations(library_id);
            CREATE INDEX IF NOT EXISTS media_observations_last_checked_at ON media_observations(last_checked_at);",
        )
        .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
