use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        if !manager
            .has_column("reading_duration_total", "today_date")
            .await?
        {
            conn.execute_unprepared(
                "ALTER TABLE reading_duration_total ADD COLUMN today_date TEXT",
            )
            .await?;
        }
        if !manager
            .has_column("reading_duration_total", "today_ms")
            .await?
        {
            conn.execute_unprepared("ALTER TABLE reading_duration_total ADD COLUMN today_ms INTEGER NOT NULL DEFAULT 0 CHECK (today_ms >= 0)")
                .await?;
        }
        if !manager
            .has_column("reading_duration_total", "upgrade_date")
            .await?
        {
            conn.execute_unprepared(
                "ALTER TABLE reading_duration_total ADD COLUMN upgrade_date TEXT",
            )
            .await?;
        }
        // The connection initializer clears the notice for a genuinely new DB.
        // Existing lifetime milliseconds remain untouched; history cannot supply
        // a trustworthy daily subtotal or a manually chosen reading status.
        conn.execute_unprepared("UPDATE reading_duration_total SET today_date = date('now', 'localtime'), upgrade_date = date('now', 'localtime') WHERE id = 1")
            .await?;
        conn.execute_unprepared("DROP TABLE IF EXISTS comic_finished_marks")
            .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Err(DbErr::Migration(
            "duration-only statistics cannot restore discarded automatic completion marks".into(),
        ))
    }
}
