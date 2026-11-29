use sea_orm_migration::prelude::*;

/// Unclassified archive ingest sessions (ADR-0079 / #682).
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        conn.execute_unprepared(
            "CREATE TABLE IF NOT EXISTS image_set_ingest_sessions (
                session_id TEXT PRIMARY KEY NOT NULL,
                library_id TEXT NOT NULL REFERENCES libraries(library_id) ON DELETE CASCADE ON UPDATE CASCADE,
                source_relative_path TEXT NOT NULL,
                target_image_set_id TEXT NOT NULL REFERENCES image_sets(image_set_id) ON DELETE CASCADE ON UPDATE CASCADE,
                state TEXT NOT NULL CHECK (state IN ('in_progress', 'completed')),
                source_retired INTEGER NOT NULL DEFAULT 0 CHECK (source_retired IN (0, 1)),
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                UNIQUE (library_id, source_relative_path)
            );",
        )
        .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
