use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager
            .get_connection()
            .execute_unprepared(
                "CREATE TABLE IF NOT EXISTS image_set_content_fingerprints (
                image_set_id TEXT PRIMARY KEY NOT NULL REFERENCES image_sets(image_set_id) ON DELETE CASCADE,
                digest TEXT NOT NULL,
                loose_count INTEGER NOT NULL,
                total_size INTEGER NOT NULL,
                max_modified_ms INTEGER NOT NULL
            )",
            )
            .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
