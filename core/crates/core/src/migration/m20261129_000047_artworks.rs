use sea_orm_migration::prelude::*;

/// Artwork catalog tables (ADR-0079 / #681). Replaces submission product model.
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        conn.execute_unprepared(
            "CREATE TABLE IF NOT EXISTS artworks (
                artwork_id TEXT PRIMARY KEY NOT NULL,
                library_id TEXT NOT NULL REFERENCES libraries(library_id) ON DELETE CASCADE ON UPDATE CASCADE,
                image_set_id TEXT NOT NULL REFERENCES image_sets(image_set_id) ON DELETE CASCADE ON UPDATE CASCADE,
                title TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0,
                trashed INTEGER NOT NULL DEFAULT 0 CHECK (trashed IN (0, 1)),
                trashed_at INTEGER
            );
            CREATE INDEX IF NOT EXISTS artworks_by_set
                ON artworks(image_set_id, sort_order, artwork_id);
            CREATE INDEX IF NOT EXISTS artworks_by_library
                ON artworks(library_id);

            CREATE TABLE IF NOT EXISTS artwork_pages (
                artwork_id TEXT NOT NULL REFERENCES artworks(artwork_id) ON DELETE CASCADE ON UPDATE CASCADE,
                image_set_image_id TEXT NOT NULL REFERENCES image_set_images(image_set_image_id) ON DELETE CASCADE ON UPDATE CASCADE,
                sort_order INTEGER NOT NULL,
                trashed INTEGER NOT NULL DEFAULT 0 CHECK (trashed IN (0, 1)),
                trashed_at INTEGER,
                PRIMARY KEY (artwork_id, image_set_image_id),
                UNIQUE (image_set_image_id)
            );
            CREATE INDEX IF NOT EXISTS artwork_pages_by_artwork
                ON artwork_pages(artwork_id, sort_order, image_set_image_id);

            CREATE TABLE IF NOT EXISTS artwork_links (
                artwork_id TEXT NOT NULL REFERENCES artworks(artwork_id) ON DELETE CASCADE ON UPDATE CASCADE,
                url TEXT NOT NULL,
                sort_order INTEGER NOT NULL,
                PRIMARY KEY (artwork_id, sort_order)
            );

            CREATE TABLE IF NOT EXISTS artwork_tags (
                artwork_id TEXT NOT NULL REFERENCES artworks(artwork_id) ON DELETE CASCADE ON UPDATE CASCADE,
                tag_name TEXT NOT NULL REFERENCES tags(name) ON DELETE CASCADE,
                PRIMARY KEY (artwork_id, tag_name)
            );
            CREATE INDEX IF NOT EXISTS artwork_tags_by_name ON artwork_tags(tag_name);

            CREATE TABLE IF NOT EXISTS artwork_parodies (
                artwork_id TEXT NOT NULL REFERENCES artworks(artwork_id) ON DELETE CASCADE ON UPDATE CASCADE,
                parody_name TEXT NOT NULL REFERENCES parodies(name) ON DELETE CASCADE,
                PRIMARY KEY (artwork_id, parody_name)
            );
            CREATE INDEX IF NOT EXISTS artwork_parodies_by_name ON artwork_parodies(parody_name);

            CREATE TABLE IF NOT EXISTS artwork_characters (
                artwork_id TEXT NOT NULL REFERENCES artworks(artwork_id) ON DELETE CASCADE ON UPDATE CASCADE,
                character_name TEXT NOT NULL REFERENCES characters(name) ON DELETE CASCADE,
                PRIMARY KEY (artwork_id, character_name)
            );
            CREATE INDEX IF NOT EXISTS artwork_characters_by_name ON artwork_characters(character_name);",
        )
        .await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
