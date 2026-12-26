//! Incremental upsert/delete for comic/series search documents.

use sea_orm::{ConnectionTrait, DatabaseTransaction, Statement, Value};

use crate::comic::ComicDto;
use crate::db::map_db_err;
use crate::error::HentaiError;

fn join_names(names: &[String]) -> String {
    names
        .iter()
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .collect::<Vec<_>>()
        .join(" ")
}

/// Rebuild one comic search document from live catalog tables.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn refresh_comic_search_doc_by_id(
    db: &impl ConnectionTrait,
    comic_id: &str,
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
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
                SELECT group_concat(term, ' ') FROM (SELECT m.name AS term FROM comic_chips j JOIN metadata_chips m ON m.id=j.chip_id JOIN chip_catalogs cat ON cat.id=m.catalog_id WHERE j.comic_id=c.comic_id AND (cat.semantic='Tag' OR cat.semantic IS NULL) UNION SELECT a.name AS term FROM chip_aliases a JOIN comic_chips j ON j.chip_id=a.chip_id WHERE j.comic_id=c.comic_id)
            ), ''),
            COALESCE((
                SELECT group_concat(cc.character_name, ' ')
                FROM comic_characters cc WHERE cc.comic_id = c.comic_id
            ), ''),
            COALESCE((
                SELECT group_concat(cp.parody_name, ' ')
                FROM comic_parodies cp WHERE cp.comic_id = c.comic_id
            ), ''),
            COALESCE(m.description, '')
         FROM comics c
         INNER JOIN comic_meta m ON m.comic_id = c.comic_id
         WHERE c.comic_id = ?
         ON CONFLICT(comic_id) DO UPDATE SET
            library_id = excluded.library_id,
            title = excluded.title,
            authors = excluded.authors,
            tags = excluded.tags,
            characters = excluded.characters,
            parodies = excluded.parodies,
            description = excluded.description",
        [Value::String(Some(Box::new(comic_id.to_string())))],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Rebuild comic search docs (and containing series docs) for many comics.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn refresh_search_docs_for_comic_ids(
    db: &impl ConnectionTrait,
    comic_ids: &[String],
) -> Result<(), HentaiError> {
    for comic_id in comic_ids {
        refresh_comic_search_doc_by_id(db, comic_id).await?;
        refresh_series_search_docs_for_comic(db, comic_id).await?;
    }
    Ok(())
}

/// Refresh search docs for every series that contains `comic_id`.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn refresh_series_search_docs_for_comic(
    db: &impl ConnectionTrait,
    comic_id: &str,
) -> Result<(), HentaiError> {
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT DISTINCT series_id FROM series_items WHERE comic_id = ?",
            [Value::String(Some(Box::new(comic_id.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    for row in rows {
        let Ok(series_id) = row.try_get_by_index::<String>(0) else {
            continue;
        };
        upsert_series_search_doc(db, &series_id).await?;
    }
    Ok(())
}

/// Upsert one comic search document from a write-set DTO (triggers refresh FTS).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn upsert_comic_search_doc(
    db: &impl ConnectionTrait,
    comic: &ComicDto,
) -> Result<(), HentaiError> {
    let authors = join_names(&comic.author_names());
    let extra = db.query_all(Statement::from_sql_and_values(sea_orm::DatabaseBackend::Sqlite,
        "SELECT m.name AS term FROM comic_chips j JOIN metadata_chips m ON m.id=j.chip_id JOIN chip_catalogs c ON c.id=m.catalog_id WHERE j.comic_id=? AND c.semantic IS NULL UNION SELECT a.name AS term FROM chip_aliases a JOIN comic_chips j ON j.chip_id=a.chip_id WHERE j.comic_id=?",
        [Value::from(comic.comic_id.clone()),Value::from(comic.comic_id.clone())])).await.map_err(|e|map_db_err(&e))?;
    let mut tag_names = comic.tags.clone();
    for row in extra {
        tag_names.push(
            row.try_get_by_index::<String>(0)
                .map_err(|e| map_db_err(&e))?,
        );
    }
    let tags = join_names(&tag_names);
    let characters = join_names(&comic.characters);
    let parodies = join_names(&comic.parodies);
    let description = comic.description.clone().unwrap_or_default();
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO comic_search_doc (
            comic_id, library_id, title, authors, tags, characters, parodies, description
         ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(comic_id) DO UPDATE SET
            library_id = excluded.library_id,
            title = excluded.title,
            authors = excluded.authors,
            tags = excluded.tags,
            characters = excluded.characters,
            parodies = excluded.parodies,
            description = excluded.description",
        [
            Value::String(Some(Box::new(comic.comic_id.clone()))),
            Value::String(Some(Box::new(comic.library_id.clone()))),
            Value::String(Some(Box::new(comic.title.clone()))),
            Value::String(Some(Box::new(authors))),
            Value::String(Some(Box::new(tags))),
            Value::String(Some(Box::new(characters))),
            Value::String(Some(Box::new(parodies))),
            Value::String(Some(Box::new(description))),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Upserts the comic search docs from dtos.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn upsert_comic_search_docs_from_dtos(
    db: &DatabaseTransaction,
    comics: &[ComicDto],
) -> Result<(), HentaiError> {
    for comic in comics {
        if comic.page_count <= 0 {
            continue;
        }
        upsert_comic_search_doc(db, comic).await?;
    }
    Ok(())
}

/// Deletes the comic search docs.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_comic_search_docs(
    db: &DatabaseTransaction,
    comic_ids: &[String],
) -> Result<(), HentaiError> {
    const BATCH: usize = 500;
    if comic_ids.is_empty() {
        return Ok(());
    }
    for chunk in comic_ids.chunks(BATCH) {
        let placeholders = chunk.iter().map(|_| "?").collect::<Vec<_>>().join(",");
        let values: Vec<Value> = chunk
            .iter()
            .map(|id| Value::String(Some(Box::new(id.clone()))))
            .collect();
        db.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!("DELETE FROM comic_search_doc WHERE comic_id IN ({placeholders})"),
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Rebuild one series search document from live junction aggregates.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn upsert_series_search_doc(
    db: &impl ConnectionTrait,
    series_id: &str,
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT INTO series_search_doc (
            series_id, library_id, name, authors, tags, characters, parodies, folder_leaf
         )
         SELECT
            s.series_id,
            s.library_id,
            COALESCE(s.name, ''),
            COALESCE((
                SELECT group_concat(name, ' ') FROM (
                    SELECT DISTINCT au.name AS name
                    FROM series_items si
                    INNER JOIN comic_authors ca ON ca.comic_id = si.comic_id
                    INNER JOIN authors au ON au.id = ca.author_id
                    WHERE si.series_id = s.series_id
                )
            ), ''),
            COALESCE((
                SELECT group_concat(name, ' ') FROM (
                    SELECT DISTINCT m.name AS name FROM series_items si
                    JOIN comic_chips j ON j.comic_id=si.comic_id JOIN metadata_chips m ON m.id=j.chip_id
                    JOIN chip_catalogs cat ON cat.id=m.catalog_id
                    WHERE si.series_id=s.series_id AND (cat.semantic='Tag' OR cat.semantic IS NULL)
                    UNION SELECT DISTINCT a.name AS name FROM series_items si
                    JOIN comic_chips j ON j.comic_id=si.comic_id JOIN chip_aliases a ON a.chip_id=j.chip_id
                    WHERE si.series_id=s.series_id
                )
            ), ''),
            COALESCE((
                SELECT group_concat(name, ' ') FROM (
                    SELECT DISTINCT cc.character_name AS name
                    FROM series_items si
                    INNER JOIN comic_characters cc ON cc.comic_id = si.comic_id
                    WHERE si.series_id = s.series_id
                )
            ), ''),
            COALESCE((
                SELECT group_concat(name, ' ') FROM (
                    SELECT DISTINCT cp.parody_name AS name
                    FROM series_items si
                    INNER JOIN comic_parodies cp ON cp.comic_id = si.comic_id
                    WHERE si.series_id = s.series_id
                )
            ), ''),
            COALESCE(s.folder_path, '')
         FROM series s
         WHERE s.series_id = ?
         ON CONFLICT(series_id) DO UPDATE SET
            library_id = excluded.library_id,
            name = excluded.name,
            authors = excluded.authors,
            tags = excluded.tags,
            characters = excluded.characters,
            parodies = excluded.parodies,
            folder_leaf = excluded.folder_leaf",
        [Value::String(Some(Box::new(series_id.to_string())))],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Upserts the series search docs for library.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn upsert_series_search_docs_for_library(
    db: &DatabaseTransaction,
    library_id: Option<&str>,
) -> Result<(), HentaiError> {
    let sql = if library_id.is_some() {
        "SELECT series_id FROM series WHERE library_id = ?"
    } else {
        "SELECT series_id FROM series"
    };
    let values: Vec<Value> =
        library_id.map_or_default(|id| vec![Value::String(Some(Box::new(id.to_string())))]);
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    for row in rows {
        let series_id: String = row
            .try_get_by_index::<String>(0)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
        upsert_series_search_doc(db, &series_id).await?;
    }
    Ok(())
}

/// Deletes the series search docs.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_series_search_docs(
    db: &impl ConnectionTrait,
    series_ids: &[String],
) -> Result<(), HentaiError> {
    if series_ids.is_empty() {
        return Ok(());
    }
    let placeholders = series_ids.iter().map(|_| "?").collect::<Vec<_>>().join(",");
    let values: Vec<Value> = series_ids
        .iter()
        .map(|id| Value::String(Some(Box::new(id.clone()))))
        .collect();
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM series_search_doc WHERE series_id IN ({placeholders})"),
        values,
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Full rebuild (tests / repair). Clears docs then re-inserts from catalog tables.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn reindex_all_search_docs(db: &DatabaseTransaction) -> Result<(), HentaiError> {
    db.execute_unprepared("DELETE FROM comic_search_doc")
        .await
        .map_err(|e| map_db_err(&e))?;
    db.execute_unprepared("DELETE FROM series_search_doc")
        .await
        .map_err(|e| map_db_err(&e))?;
    db.execute_unprepared(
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
                SELECT group_concat(term, ' ') FROM (SELECT m.name AS term FROM comic_chips j JOIN metadata_chips m ON m.id=j.chip_id JOIN chip_catalogs cat ON cat.id=m.catalog_id WHERE j.comic_id=c.comic_id AND (cat.semantic='Tag' OR cat.semantic IS NULL) UNION SELECT a.name AS term FROM chip_aliases a JOIN comic_chips j ON j.chip_id=a.chip_id WHERE j.comic_id=c.comic_id)
            ), ''),
            COALESCE((
                SELECT group_concat(cc.character_name, ' ')
                FROM comic_characters cc WHERE cc.comic_id = c.comic_id
            ), ''),
            COALESCE((
                SELECT group_concat(cp.parody_name, ' ')
                FROM comic_parodies cp WHERE cp.comic_id = c.comic_id
            ), ''),
            COALESCE(m.description, '')
         FROM comics c
         INNER JOIN comic_meta m ON m.comic_id = c.comic_id",
    )
    .await
    .map_err(|e| map_db_err(&e))?;
    upsert_series_search_docs_for_library(db, None).await?;
    Ok(())
}
