use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        conn.execute_unprepared(
            "CREATE TABLE IF NOT EXISTS comic_collections (
                collection_id TEXT PRIMARY KEY NOT NULL,
                library_id TEXT NOT NULL REFERENCES libraries(library_id) ON DELETE CASCADE ON UPDATE CASCADE,
                name TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS comic_collections_by_library
                ON comic_collections(library_id);
            CREATE TABLE IF NOT EXISTS comic_collection_members (
                collection_id TEXT NOT NULL REFERENCES comic_collections(collection_id) ON DELETE CASCADE ON UPDATE CASCADE,
                comic_id TEXT NOT NULL REFERENCES comics(comic_id) ON DELETE CASCADE ON UPDATE CASCADE,
                sort_order INTEGER NOT NULL,
                PRIMARY KEY (collection_id, comic_id)
            );
            CREATE INDEX IF NOT EXISTS comic_collection_members_by_comic
                ON comic_collection_members(comic_id);",
        )
        .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
