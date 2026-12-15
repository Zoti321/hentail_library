use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

// The revision is transactionally updated even for single-Comic writes outside ADR-0026.
// Decisions, reading history and derived thumbnail maintenance are independent of discovery.
#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let db = manager.get_connection();
        db.execute_unprepared("CREATE TABLE IF NOT EXISTS library_catalog_revisions (library_id TEXT PRIMARY KEY NOT NULL,revision INTEGER NOT NULL);
            INSERT OR IGNORE INTO library_catalog_revisions SELECT library_id,0 FROM libraries;").await?;
        db.execute_unprepared(
            "CREATE TRIGGER IF NOT EXISTS revision_author_rename
            AFTER UPDATE OF name ON authors WHEN NEW.name <> OLD.name BEGIN
            UPDATE library_catalog_revisions SET revision = revision + 1
            WHERE library_id IN (SELECT c.library_id FROM comics c
                JOIN comic_authors a ON a.comic_id = c.comic_id WHERE a.author_id = NEW.id);
            END;",
        )
        .await?;
        for table in [
            "libraries",
            "comics",
            "series",
            "comic_collections",
            "library_resource_snapshots",
            "comic_meta",
            "comic_authors",
            "comic_tags",
            "comic_parodies",
            "comic_characters",
            "series_items",
            "comic_collection_members",
            "comic_content_fingerprints",
        ] {
            let direct = matches!(
                table,
                "libraries"
                    | "comics"
                    | "series"
                    | "comic_collections"
                    | "library_resource_snapshots"
            );
            for (op, row) in [("INSERT", "NEW"), ("DELETE", "OLD"), ("UPDATE", "NEW")] {
                let owner = if direct {
                    format!("{row}.library_id")
                } else {
                    format!("(SELECT library_id FROM comics WHERE comic_id={row}.comic_id)")
                };
                let old = if op == "UPDATE" && direct {
                    "UPDATE library_catalog_revisions SET revision=revision+1 WHERE library_id=OLD.library_id AND OLD.library_id<>NEW.library_id;"
                } else {
                    ""
                };
                db.execute_unprepared(&format!(
                    "CREATE TRIGGER IF NOT EXISTS revision_{table}_{op} AFTER {op} ON {table}
                    WHEN {owner} IS NOT NULL BEGIN
                    {old}
                    INSERT INTO library_catalog_revisions(library_id,revision) VALUES ({owner},1)
                    ON CONFLICT(library_id) DO UPDATE SET revision=revision+1;
                    END;"
                ))
                .await?;
            }
        }
        Ok(())
    }
    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
