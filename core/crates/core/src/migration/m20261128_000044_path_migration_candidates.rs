use sea_orm_migration::prelude::*;

/// ADR-0073: ambiguous content-digest path migration confirmation gate.
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager
            .get_connection()
            .execute_unprepared(
                "CREATE TABLE path_migration_candidates (
                    library_id TEXT NOT NULL REFERENCES libraries(library_id) ON DELETE CASCADE ON UPDATE CASCADE,
                    resource_type TEXT NOT NULL,
                    digest TEXT NOT NULL,
                    from_comic_id TEXT NOT NULL,
                    to_comic_id TEXT NOT NULL,
                    status TEXT NOT NULL,
                    updated_at INTEGER NOT NULL,
                    PRIMARY KEY (library_id, from_comic_id, to_comic_id)
                )",
            )
            .await?;
        manager
            .get_connection()
            .execute_unprepared(
                "CREATE INDEX IF NOT EXISTS path_migration_candidates_by_library_status
                 ON path_migration_candidates(library_id, status)",
            )
            .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
