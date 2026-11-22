use sea_orm::{ConnectionTrait, Statement};
use sea_orm_migration::prelude::*;

/// Drop platform Author image cache / display name; add user-upload thumbnails (ADR-0069).
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        // Single-connection batch: PRAGMA foreign_keys is connection-scoped (see m20261003).
        let mut sql = String::from(
            "PRAGMA foreign_keys = OFF;
DROP TABLE IF EXISTS author_image_cache;",
        );
        if table_exists(conn, "author_links").await? {
            sql.push_str(
                "
CREATE TABLE author_links_new (
  id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
  author_id INTEGER NOT NULL,
  platform TEXT NOT NULL,
  url TEXT NOT NULL,
  sort_key INTEGER NOT NULL DEFAULT 0,
  version INTEGER NOT NULL DEFAULT 1,
  FOREIGN KEY(author_id) REFERENCES authors(id) ON DELETE CASCADE
);
INSERT INTO author_links_new (id, author_id, platform, url, sort_key, version)
SELECT id, author_id, platform, url, sort_key, COALESCE(version, 1) FROM author_links;
DROP TABLE author_links;
ALTER TABLE author_links_new RENAME TO author_links;
CREATE INDEX IF NOT EXISTS idx_author_links_author_id ON author_links (author_id);",
            );
        }
        sql.push_str(
            "
CREATE TABLE IF NOT EXISTS author_image_thumbnails (
  author_id INTEGER NOT NULL,
  slot TEXT NOT NULL CHECK(slot IN ('avatar', 'background')),
  thumbnail BLOB NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (author_id, slot),
  FOREIGN KEY (author_id) REFERENCES authors(id) ON DELETE CASCADE
);
PRAGMA foreign_keys = ON",
        );
        conn.execute_unprepared(&sql).await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}

async fn table_exists<C: ConnectionTrait>(conn: &C, table: &str) -> Result<bool, DbErr> {
    let row = conn
        .query_one(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT 1 FROM sqlite_master WHERE type='table' AND name='{table}' LIMIT 1"
            ),
        ))
        .await?;
    Ok(row.is_some())
}
