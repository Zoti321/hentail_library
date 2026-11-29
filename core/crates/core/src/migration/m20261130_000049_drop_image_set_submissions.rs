use sea_orm_migration::prelude::*;

/// Drops the legacy Image set submission tables and the workspace exclude column (ADR-0079).
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        conn.execute_unprepared(
            "DROP TABLE IF EXISTS image_set_submission_members;
            DROP TABLE IF EXISTS image_set_submissions;
            ALTER TABLE image_set_images DROP COLUMN excluded;",
        )
        .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
