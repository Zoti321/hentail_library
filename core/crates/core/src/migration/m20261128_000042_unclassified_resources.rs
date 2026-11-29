use sea_orm::{ConnectionTrait, Statement};
use sea_orm_migration::prelude::*;

/// ADR-0071: Unclassified resources; drop archive carriers; demote non-conforming catalog rows.
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        let backend = manager.get_database_backend();

        // Demote nested / archive-member Image set images and root-archive sets before dropping carriers.
        if table_exists(conn, backend, "image_set_images").await? {
            conn.execute_unprepared(
                "DELETE FROM image_set_images
                 WHERE member_path != ''
                    OR carrier_kind != 'loose'
                    OR instr(carrier_relative_path, '/') = 0
                    OR instr(substr(carrier_relative_path, instr(carrier_relative_path, '/') + 1), '/') > 0",
            )
            .await?;
        }
        if table_exists(conn, backend, "image_sets").await? {
            conn.execute_unprepared(
                "DELETE FROM image_sets
                 WHERE lower(relative_path) LIKE '%.zip'
                    OR lower(relative_path) LIKE '%.cbz'
                    OR lower(relative_path) LIKE '%.rar'
                    OR lower(relative_path) LIKE '%.cbr'
                    OR lower(relative_path) LIKE '%.7z'
                    OR lower(relative_path) LIKE '%.cb7'",
            )
            .await?;
        }
        if table_exists(conn, backend, "image_set_submission_members").await?
            && table_exists(conn, backend, "image_set_images").await?
        {
            conn.execute_unprepared(
                "DELETE FROM image_set_submission_members
                 WHERE image_set_image_id NOT IN (SELECT image_set_image_id FROM image_set_images)",
            )
            .await?;
        }

        if table_exists(conn, backend, "image_set_carriers").await? {
            conn.execute_unprepared("DROP TABLE image_set_carriers")
                .await?;
        }

        if !table_exists(conn, backend, "unclassified_resources").await? {
            conn.execute_unprepared(
                "CREATE TABLE unclassified_resources (
                    library_id TEXT NOT NULL REFERENCES libraries(library_id) ON DELETE CASCADE ON UPDATE CASCADE,
                    relative_path TEXT NOT NULL,
                    kind TEXT NOT NULL,
                    observed_size INTEGER NOT NULL,
                    observed_modified_ms INTEGER NOT NULL,
                    image_set_id TEXT,
                    created_at INTEGER NOT NULL,
                    PRIMARY KEY (library_id, relative_path)
                )",
            )
            .await?;
            conn.execute_unprepared(
                "CREATE INDEX IF NOT EXISTS unclassified_resources_by_set
                 ON unclassified_resources(image_set_id)",
            )
            .await?;
        }
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}

async fn table_exists<C: ConnectionTrait>(
    conn: &C,
    backend: sea_orm::DatabaseBackend,
    table: &str,
) -> Result<bool, DbErr> {
    let row = conn
        .query_one(Statement::from_string(
            backend,
            format!(
                "SELECT 1 FROM sqlite_master WHERE type='table' AND name='{table}' LIMIT 1"
            ),
        ))
        .await?;
    Ok(row.is_some())
}
