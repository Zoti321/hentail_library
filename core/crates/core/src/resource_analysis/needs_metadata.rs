use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

use crate::comic::visibility::visible_comic_sql;
use crate::comic::NEEDS_METADATA_SQL;
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;

use super::types::NeedsMetadataRowDto;

/// Read-only Needs metadata work queue for Resource status and storage analysis.
///
/// Uses the same predicate as catalog `needs_metadata_only` (GLOSSARY). Applies
/// Healthy mode and Comic trash exclusion. Never writes metadata.
///
/// # Errors
/// Returns DB failures while listing queue rows.
pub async fn query_needs_metadata(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<NeedsMetadataRowDto>, HentaiError> {
    let db = connection()?;
    let mut sql = format!(
        "SELECT c.comic_id, c.library_id, m.title
         FROM comics c
         JOIN comic_meta m ON m.comic_id = c.comic_id
         WHERE {}
           AND {NEEDS_METADATA_SQL}",
        visible_comic_sql("c"),
    );
    let mut values: Vec<sea_orm::Value> = Vec::new();
    if !show_r18 {
        // Align with other resource_analysis Healthy filters (NULL-safe).
        sql.push_str(" AND (m.content_rating IS NULL OR m.content_rating != 'r18')");
    }
    if let Some(library_id) = library_id {
        sql.push_str(" AND c.library_id = ?");
        values.push(library_id.into());
    }
    sql.push_str(" ORDER BY c.library_id ASC, m.title_sort_key ASC, c.comic_id ASC");

    let rows = db
        .query_all(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;

    rows.into_iter()
        .map(|row| {
            Ok(NeedsMetadataRowDto {
                comic_id: row.try_get("", "comic_id").map_err(|e| map_db_err(&e))?,
                library_id: row.try_get("", "library_id").map_err(|e| map_db_err(&e))?,
                title: row.try_get("", "title").map_err(|e| map_db_err(&e))?,
            })
        })
        .collect()
}
