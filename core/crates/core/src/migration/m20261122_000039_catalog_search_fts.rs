use sea_orm::{ConnectionTrait, Statement};
use sea_orm_migration::prelude::*;

/// Catalog FTS5 search documents for Comic / Series browse keyword (#637).
#[derive(DeriveMigrationName)]
pub struct Migration;

/// SQLite forbids `group_concat(DISTINCT col, sep)` (DISTINCT aggregates need one arg).
/// Use an inner DISTINCT subquery, then `group_concat(col, sep)`.
const SERIES_AUTHORS_AGG: &str = "COALESCE((
    SELECT group_concat(name, ' ') FROM (
        SELECT DISTINCT au.name AS name
        FROM series_items si
        INNER JOIN comic_authors ca ON ca.comic_id = si.comic_id
        INNER JOIN authors au ON au.id = ca.author_id
        WHERE si.series_id = s.series_id
    )
), '')";

const SERIES_TAGS_AGG: &str = "COALESCE((
    SELECT group_concat(name, ' ') FROM (
        SELECT DISTINCT ct.tag_name AS name
        FROM series_items si
        INNER JOIN comic_tags ct ON ct.comic_id = si.comic_id
        WHERE si.series_id = s.series_id
    )
), '')";

const SERIES_CHARACTERS_AGG: &str = "COALESCE((
    SELECT group_concat(name, ' ') FROM (
        SELECT DISTINCT cc.character_name AS name
        FROM series_items si
        INNER JOIN comic_characters cc ON cc.comic_id = si.comic_id
        WHERE si.series_id = s.series_id
    )
), '')";

const SERIES_PARODIES_AGG: &str = "COALESCE((
    SELECT group_concat(name, ' ') FROM (
        SELECT DISTINCT cp.parody_name AS name
        FROM series_items si
        INNER JOIN comic_parodies cp ON cp.comic_id = si.comic_id
        WHERE si.series_id = s.series_id
    )
), '')";

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        let backend = manager.get_database_backend();

        // Idempotent: a previous up() may have created tables then failed on series
        // backfill (`group_concat(DISTINCT …, sep)`). Finish schema + backfill.
        ensure_comic_schema(conn).await?;
        ensure_series_schema(conn).await?;

        if table_row_count(conn, backend, "comic_search_doc").await? == 0 {
            backfill_comic_search_docs(conn).await?;
        }
        if table_row_count(conn, backend, "series_search_doc").await? == 0 {
            backfill_series_search_docs(conn).await?;
        }

        Ok(())
    }

    async fn down(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let conn = manager.get_connection();
        conn.execute_unprepared("DROP TRIGGER IF EXISTS comic_search_doc_ai")
            .await?;
        conn.execute_unprepared("DROP TRIGGER IF EXISTS comic_search_doc_ad")
            .await?;
        conn.execute_unprepared("DROP TRIGGER IF EXISTS comic_search_doc_au")
            .await?;
        conn.execute_unprepared("DROP TRIGGER IF EXISTS series_search_doc_ai")
            .await?;
        conn.execute_unprepared("DROP TRIGGER IF EXISTS series_search_doc_ad")
            .await?;
        conn.execute_unprepared("DROP TRIGGER IF EXISTS series_search_doc_au")
            .await?;
        conn.execute_unprepared("DROP TABLE IF EXISTS comic_search_fts")
            .await?;
        conn.execute_unprepared("DROP TABLE IF EXISTS series_search_fts")
            .await?;
        conn.execute_unprepared("DROP TABLE IF EXISTS comic_search_doc")
            .await?;
        conn.execute_unprepared("DROP TABLE IF EXISTS series_search_doc")
            .await?;
        Ok(())
    }
}

async fn ensure_comic_schema<C: ConnectionTrait>(conn: &C) -> Result<(), DbErr> {
    conn.execute_unprepared(
        "CREATE TABLE IF NOT EXISTS comic_search_doc (
            rowid INTEGER PRIMARY KEY,
            comic_id TEXT NOT NULL UNIQUE,
            library_id TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            authors TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            characters TEXT NOT NULL DEFAULT '',
            parodies TEXT NOT NULL DEFAULT '',
            description TEXT NOT NULL DEFAULT ''
        )",
    )
    .await?;

    if !fts_table_exists(conn).await? {
        conn.execute_unprepared(
            "CREATE VIRTUAL TABLE comic_search_fts USING fts5(
                title, authors, tags, characters, parodies, description,
                content='comic_search_doc',
                content_rowid='rowid',
                tokenize='trigram'
            )",
        )
        .await?;
    }

    conn.execute_unprepared(
        "CREATE TRIGGER IF NOT EXISTS comic_search_doc_ai AFTER INSERT ON comic_search_doc BEGIN
            INSERT INTO comic_search_fts(
                rowid, title, authors, tags, characters, parodies, description
            ) VALUES (
                new.rowid, new.title, new.authors, new.tags, new.characters,
                new.parodies, new.description
            );
        END",
    )
    .await?;
    conn.execute_unprepared(
        "CREATE TRIGGER IF NOT EXISTS comic_search_doc_ad AFTER DELETE ON comic_search_doc BEGIN
            INSERT INTO comic_search_fts(
                comic_search_fts, rowid, title, authors, tags, characters, parodies, description
            ) VALUES (
                'delete', old.rowid, old.title, old.authors, old.tags, old.characters,
                old.parodies, old.description
            );
        END",
    )
    .await?;
    conn.execute_unprepared(
        "CREATE TRIGGER IF NOT EXISTS comic_search_doc_au AFTER UPDATE ON comic_search_doc BEGIN
            INSERT INTO comic_search_fts(
                comic_search_fts, rowid, title, authors, tags, characters, parodies, description
            ) VALUES (
                'delete', old.rowid, old.title, old.authors, old.tags, old.characters,
                old.parodies, old.description
            );
            INSERT INTO comic_search_fts(
                rowid, title, authors, tags, characters, parodies, description
            ) VALUES (
                new.rowid, new.title, new.authors, new.tags, new.characters,
                new.parodies, new.description
            );
        END",
    )
    .await?;
    Ok(())
}

async fn ensure_series_schema<C: ConnectionTrait>(conn: &C) -> Result<(), DbErr> {
    conn.execute_unprepared(
        "CREATE TABLE IF NOT EXISTS series_search_doc (
            rowid INTEGER PRIMARY KEY,
            series_id TEXT NOT NULL UNIQUE,
            library_id TEXT NOT NULL,
            name TEXT NOT NULL DEFAULT '',
            authors TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            characters TEXT NOT NULL DEFAULT '',
            parodies TEXT NOT NULL DEFAULT '',
            folder_leaf TEXT NOT NULL DEFAULT ''
        )",
    )
    .await?;

    if !series_fts_table_exists(conn).await? {
        conn.execute_unprepared(
            "CREATE VIRTUAL TABLE series_search_fts USING fts5(
                name, authors, tags, characters, parodies, folder_leaf,
                content='series_search_doc',
                content_rowid='rowid',
                tokenize='trigram'
            )",
        )
        .await?;
    }

    conn.execute_unprepared(
        "CREATE TRIGGER IF NOT EXISTS series_search_doc_ai AFTER INSERT ON series_search_doc BEGIN
            INSERT INTO series_search_fts(
                rowid, name, authors, tags, characters, parodies, folder_leaf
            ) VALUES (
                new.rowid, new.name, new.authors, new.tags, new.characters,
                new.parodies, new.folder_leaf
            );
        END",
    )
    .await?;
    conn.execute_unprepared(
        "CREATE TRIGGER IF NOT EXISTS series_search_doc_ad AFTER DELETE ON series_search_doc BEGIN
            INSERT INTO series_search_fts(
                series_search_fts, rowid, name, authors, tags, characters, parodies, folder_leaf
            ) VALUES (
                'delete', old.rowid, old.name, old.authors, old.tags, old.characters,
                old.parodies, old.folder_leaf
            );
        END",
    )
    .await?;
    conn.execute_unprepared(
        "CREATE TRIGGER IF NOT EXISTS series_search_doc_au AFTER UPDATE ON series_search_doc BEGIN
            INSERT INTO series_search_fts(
                series_search_fts, rowid, name, authors, tags, characters, parodies, folder_leaf
            ) VALUES (
                'delete', old.rowid, old.name, old.authors, old.tags, old.characters,
                old.parodies, old.folder_leaf
            );
            INSERT INTO series_search_fts(
                rowid, name, authors, tags, characters, parodies, folder_leaf
            ) VALUES (
                new.rowid, new.name, new.authors, new.tags, new.characters,
                new.parodies, new.folder_leaf
            );
        END",
    )
    .await?;
    Ok(())
}

async fn backfill_comic_search_docs<C: ConnectionTrait>(conn: &C) -> Result<(), DbErr> {
    conn.execute_unprepared(
        "INSERT INTO comic_search_doc (
            comic_id, library_id, title, authors, tags, characters, parodies, description
        )
        SELECT
            c.comic_id,
            c.library_id,
            COALESCE(m.title, ''),
            COALESCE((
                SELECT group_concat(au.name, ' ')
                FROM comic_authors ca
                INNER JOIN authors au ON au.id = ca.author_id
                WHERE ca.comic_id = c.comic_id
            ), ''),
            COALESCE((
                SELECT group_concat(ct.tag_name, ' ')
                FROM comic_tags ct
                WHERE ct.comic_id = c.comic_id
            ), ''),
            COALESCE((
                SELECT group_concat(cc.character_name, ' ')
                FROM comic_characters cc
                WHERE cc.comic_id = c.comic_id
            ), ''),
            COALESCE((
                SELECT group_concat(cp.parody_name, ' ')
                FROM comic_parodies cp
                WHERE cp.comic_id = c.comic_id
            ), ''),
            COALESCE(m.description, '')
        FROM comics c
        INNER JOIN comic_meta m ON m.comic_id = c.comic_id",
    )
    .await?;
    Ok(())
}

async fn backfill_series_search_docs<C: ConnectionTrait>(conn: &C) -> Result<(), DbErr> {
    let sql = format!(
        "INSERT INTO series_search_doc (
            series_id, library_id, name, authors, tags, characters, parodies, folder_leaf
        )
        SELECT
            s.series_id,
            s.library_id,
            COALESCE(s.name, ''),
            {SERIES_AUTHORS_AGG},
            {SERIES_TAGS_AGG},
            {SERIES_CHARACTERS_AGG},
            {SERIES_PARODIES_AGG},
            COALESCE(s.folder_path, '')
        FROM series s"
    );
    conn.execute_unprepared(&sql).await?;
    Ok(())
}

async fn fts_table_exists<C: ConnectionTrait>(conn: &C) -> Result<bool, DbErr> {
    master_has(conn, "comic_search_fts").await
}

async fn series_fts_table_exists<C: ConnectionTrait>(conn: &C) -> Result<bool, DbErr> {
    master_has(conn, "series_search_fts").await
}

async fn master_has<C: ConnectionTrait>(conn: &C, name: &str) -> Result<bool, DbErr> {
    let row = conn
        .query_one(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT 1 FROM sqlite_master WHERE name='{name}' LIMIT 1"
            ),
        ))
        .await?;
    Ok(row.is_some())
}

async fn table_row_count<C: ConnectionTrait>(
    conn: &C,
    backend: sea_orm::DatabaseBackend,
    table: &str,
) -> Result<i64, DbErr> {
    let row = conn
        .query_one(Statement::from_string(
            backend,
            format!("SELECT COUNT(*) FROM {table}"),
        ))
        .await?
        .ok_or_else(|| DbErr::Custom(format!("missing count row for {table}")))?;
    row.try_get_by_index::<i64>(0)
}
