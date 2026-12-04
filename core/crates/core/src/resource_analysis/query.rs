use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

use crate::db::{connection, map_db_err};
use crate::error::HentaiError;

use super::store::parse_accessibility;
use super::types::MediaObservationDto;

/// Read cached Media observations only; never touches [`ResourceAccess`].
///
/// # Errors
/// Returns DB failures while reading the Media observation cache.
pub async fn query_media_observations(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<MediaObservationDto>, HentaiError> {
    query_media_observations_impl(library_id, show_r18).await
}

async fn query_media_observations_impl(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<MediaObservationDto>, HentaiError> {
    let db = connection()?;
    let mut sql = String::from(
        "SELECT o.resource_key, o.library_id, o.resource_kind, o.accessibility,
            o.observed_modified_ms, o.observed_size, o.catalog_modified_ms, o.catalog_size,
            o.last_checked_at
        FROM media_observations o
        JOIN libraries l ON l.library_id = o.library_id
        LEFT JOIN comics c ON o.resource_kind = 'comic'
            AND c.comic_id = substr(o.resource_key, 7)
            AND c.library_id = o.library_id
        LEFT JOIN comic_meta m ON m.comic_id = c.comic_id
        WHERE (c.comic_id IS NULL OR c.deleted_at IS NULL)",
    );
    let mut values: Vec<sea_orm::Value> = Vec::new();
    if !show_r18 {
        sql.push_str(
            " AND (c.comic_id IS NULL OR m.content_rating IS NULL OR m.content_rating != 'r18')",
        );
    }
    if let Some(library_id) = library_id {
        sql.push_str(" AND o.library_id = ?");
        values.push(library_id.into());
    }
    sql.push_str(" ORDER BY o.last_checked_at DESC, o.resource_key ASC");
    let rows = db
        .query_all(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut out = Vec::with_capacity(rows.len());
    for row in rows {
        let resource_key: String = row
            .try_get("", "resource_key")
            .map_err(|e| map_db_err(&e))?;
        let resource_kind: String = row
            .try_get("", "resource_kind")
            .map_err(|e| map_db_err(&e))?;
        let accessibility_raw: String = row
            .try_get("", "accessibility")
            .map_err(|e| map_db_err(&e))?;
        let accessibility = parse_accessibility(&accessibility_raw)?;
        let (comic_id, image_set_id) = resource_ids(&resource_key, &resource_kind);
        out.push(MediaObservationDto {
            resource_key,
            library_id: row.try_get("", "library_id").map_err(|e| map_db_err(&e))?,
            resource_kind,
            comic_id,
            image_set_id,
            accessibility,
            observed_modified_ms: row
                .try_get("", "observed_modified_ms")
                .map_err(|e| map_db_err(&e))?,
            observed_size: row
                .try_get("", "observed_size")
                .map_err(|e| map_db_err(&e))?,
            catalog_modified_ms: row
                .try_get("", "catalog_modified_ms")
                .map_err(|e| map_db_err(&e))?,
            catalog_size: row
                .try_get("", "catalog_size")
                .map_err(|e| map_db_err(&e))?,
            last_checked_at: row
                .try_get("", "last_checked_at")
                .map_err(|e| map_db_err(&e))?,
        });
    }
    Ok(out)
}

fn resource_ids(resource_key: &str, resource_kind: &str) -> (Option<String>, Option<String>) {
    match resource_kind {
        "comic" if let Some(id) = resource_key.strip_prefix("comic:") => {
            (Some(id.to_string()), None)
        }
        "image_set" if let Some(id) = resource_key.strip_prefix("image_set:") => {
            (None, Some(id.to_string()))
        }
        _ => (None, None),
    }
}
