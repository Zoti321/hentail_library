//! Report-only catalog ↔ Media observation reconciliation (ADR-0070).

use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

use crate::db::{connection, map_db_err};
use crate::error::HentaiError;

use super::types::{
    MediaObservationAccessibility, ReconciliationFindingDto, ReconciliationFindingKind,
};

const IMAGE_SET_CATALOG: &str = "image_set";

/// Compare in-scope catalog entries to Media observations. Read-only: never acquires the
/// library write lock and never mutates catalog tables.
///
/// # Errors
/// Returns DB failures while loading catalog / observation rows.
pub async fn query_reconciliation_findings(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<ReconciliationFindingDto>, HentaiError> {
    let mut findings = load_comic_findings(library_id, show_r18).await?;
    findings.extend(load_image_set_findings(library_id).await?);
    findings.sort_by(|a, b| {
        a.library_id
            .cmp(&b.library_id)
            .then(a.resource_key.cmp(&b.resource_key))
            .then_with(|| format!("{:?}", a.kind).cmp(&format!("{:?}", b.kind)))
    });
    Ok(findings)
}

async fn load_comic_findings(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<ReconciliationFindingDto>, HentaiError> {
    let db = connection()?;
    let mut sql = String::from(
        "SELECT c.comic_id AS catalog_entry_id, c.library_id,
            o.accessibility, o.observed_size, o.observed_modified_ms,
            o.catalog_size, o.catalog_modified_ms, o.resource_key AS observed_key
        FROM comics c
        JOIN libraries l ON l.library_id = c.library_id
        JOIN comic_meta m ON m.comic_id = c.comic_id
        LEFT JOIN media_observations o
            ON o.resource_key = 'comic:' || c.comic_id AND o.library_id = c.library_id
        WHERE c.deleted_at IS NULL
          AND l.kind IN ('local', 'remote')
          AND l.catalog_kind != ?",
    );
    let mut values: Vec<sea_orm::Value> = vec![IMAGE_SET_CATALOG.into()];
    if let Some(id) = library_id {
        sql.push_str(" AND c.library_id = ?");
        values.push(id.into());
    }
    if !show_r18 {
        sql.push_str(" AND (m.content_rating IS NULL OR m.content_rating != 'r18')");
    }
    let rows = db
        .query_all(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut out = Vec::new();
    for row in rows {
        let catalog_entry_id: String = row
            .try_get("", "catalog_entry_id")
            .map_err(|e| map_db_err(&e))?;
        let library_id: String = row.try_get("", "library_id").map_err(|e| map_db_err(&e))?;
        let observed_key: Option<String> = row
            .try_get("", "observed_key")
            .map_err(|e| map_db_err(&e))?;
        let accessibility_raw: Option<String> = row
            .try_get("", "accessibility")
            .map_err(|e| map_db_err(&e))?;
        let observed_size: Option<i64> = row
            .try_get("", "observed_size")
            .map_err(|e| map_db_err(&e))?;
        let observed_modified_ms: Option<i64> = row
            .try_get("", "observed_modified_ms")
            .map_err(|e| map_db_err(&e))?;
        let catalog_size: Option<i64> = row
            .try_get("", "catalog_size")
            .map_err(|e| map_db_err(&e))?;
        let catalog_modified_ms: Option<i64> = row
            .try_get("", "catalog_modified_ms")
            .map_err(|e| map_db_err(&e))?;
        if let Some(finding) = classify_row(
            "comic",
            &format!("comic:{catalog_entry_id}"),
            catalog_entry_id,
            library_id,
            observed_key.is_some(),
            accessibility_raw
                .as_deref()
                .and_then(MediaObservationAccessibility::parse),
            catalog_size,
            observed_size,
            catalog_modified_ms,
            observed_modified_ms,
        ) {
            out.push(finding);
        }
    }
    Ok(out)
}

async fn load_image_set_findings(
    library_id: Option<&str>,
) -> Result<Vec<ReconciliationFindingDto>, HentaiError> {
    let db = connection()?;
    let mut sql = String::from(
        "SELECT s.image_set_id AS catalog_entry_id, s.library_id,
            o.accessibility, o.observed_size, o.observed_modified_ms,
            o.catalog_size, o.catalog_modified_ms, o.resource_key AS observed_key
        FROM image_sets s
        JOIN libraries l ON l.library_id = s.library_id
        LEFT JOIN media_observations o
            ON o.resource_key = 'image_set:' || s.image_set_id AND o.library_id = s.library_id
        WHERE l.kind = 'local' AND l.catalog_kind = ? AND s.deleted_at IS NULL",
    );
    let mut values: Vec<sea_orm::Value> = vec![IMAGE_SET_CATALOG.into()];
    if let Some(id) = library_id {
        sql.push_str(" AND s.library_id = ?");
        values.push(id.into());
    }
    let rows = db
        .query_all(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut out = Vec::new();
    for row in rows {
        let catalog_entry_id: String = row
            .try_get("", "catalog_entry_id")
            .map_err(|e| map_db_err(&e))?;
        let library_id: String = row.try_get("", "library_id").map_err(|e| map_db_err(&e))?;
        let observed_key: Option<String> = row
            .try_get("", "observed_key")
            .map_err(|e| map_db_err(&e))?;
        let accessibility_raw: Option<String> = row
            .try_get("", "accessibility")
            .map_err(|e| map_db_err(&e))?;
        let observed_size: Option<i64> = row
            .try_get("", "observed_size")
            .map_err(|e| map_db_err(&e))?;
        let observed_modified_ms: Option<i64> = row
            .try_get("", "observed_modified_ms")
            .map_err(|e| map_db_err(&e))?;
        let catalog_size: Option<i64> = row
            .try_get("", "catalog_size")
            .map_err(|e| map_db_err(&e))?;
        let catalog_modified_ms: Option<i64> = row
            .try_get("", "catalog_modified_ms")
            .map_err(|e| map_db_err(&e))?;
        if let Some(finding) = classify_row(
            "image_set",
            &format!("image_set:{catalog_entry_id}"),
            catalog_entry_id,
            library_id,
            observed_key.is_some(),
            accessibility_raw
                .as_deref()
                .and_then(MediaObservationAccessibility::parse),
            catalog_size,
            observed_size,
            catalog_modified_ms,
            observed_modified_ms,
        ) {
            out.push(finding);
        }
    }
    Ok(out)
}

#[allow(clippy::too_many_arguments)]
fn classify_row(
    resource_kind: &str,
    resource_key: &str,
    catalog_entry_id: String,
    library_id: String,
    has_observation: bool,
    accessibility: Option<MediaObservationAccessibility>,
    catalog_size: Option<i64>,
    observed_size: Option<i64>,
    catalog_modified_ms: Option<i64>,
    observed_modified_ms: Option<i64>,
) -> Option<ReconciliationFindingDto> {
    let kind = if has_observation {
        match accessibility {
            Some(MediaObservationAccessibility::PathMissing) => {
                ReconciliationFindingKind::MissingResource
            }
            Some(
                MediaObservationAccessibility::PermissionDenied
                | MediaObservationAccessibility::LibraryRootUnreachable,
            ) => ReconciliationFindingKind::Inaccessible,
            Some(MediaObservationAccessibility::Accessible) => {
                if observation_changed(
                    catalog_size,
                    observed_size,
                    catalog_modified_ms,
                    observed_modified_ms,
                ) {
                    ReconciliationFindingKind::ObservationChanged
                } else {
                    return None;
                }
            }
            None => ReconciliationFindingKind::Unchecked,
        }
    } else {
        ReconciliationFindingKind::Unchecked
    };
    Some(ReconciliationFindingDto {
        kind,
        library_id,
        resource_key: resource_key.to_string(),
        resource_kind: resource_kind.to_string(),
        catalog_entry_id,
        accessibility,
        catalog_size,
        observed_size,
        catalog_modified_ms,
        observed_modified_ms,
    })
}

fn observation_changed(
    catalog_size: Option<i64>,
    observed_size: Option<i64>,
    catalog_modified_ms: Option<i64>,
    observed_modified_ms: Option<i64>,
) -> bool {
    if let (Some(c), Some(o)) = (catalog_size, observed_size) {
        if c != o {
            return true;
        }
    }
    if let (Some(c), Some(o)) = (catalog_modified_ms, observed_modified_ms) {
        if c > 0 && o > 0 && c != o {
            return true;
        }
    }
    false
}
