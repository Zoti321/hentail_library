use sea_orm_migration::prelude::*;
#[derive(DeriveMigrationName)]
pub struct Migration;
#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager.get_connection().execute_unprepared(
            "CREATE TABLE comic_reading_status (
                comic_id TEXT PRIMARY KEY NOT NULL REFERENCES comics(comic_id) ON DELETE CASCADE ON UPDATE CASCADE,
                status TEXT NOT NULL CHECK(status IN ('want_to_read', 'reading', 'read', 'on_hold', 'dropped'))
            ); CREATE INDEX comic_reading_status_by_status ON comic_reading_status(status);",
        ).await?;
        Ok(())
    }
    async fn down(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager
            .get_connection()
            .execute_unprepared("DROP TABLE comic_reading_status")
            .await?;
        Ok(())
    }
}
