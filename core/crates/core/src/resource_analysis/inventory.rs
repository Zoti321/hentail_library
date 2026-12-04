use std::collections::HashMap;

use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

use crate::comic_id::normalize_path_for_key;
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::sync::remote::normalize_remote_location_key;

const IMAGE_SET_CATALOG: &str = "image_set";
const UNCLASSIFIED_KIND: &str = "unclassified";

use super::types::{InventoryRowDto, StorageAccountingSummaryDto};

/// Catalog-only inventory and storage accounting; never touches [`ResourceAccess`].
///
/// # Errors
/// Returns DB failures while aggregating inventory rows.
pub async fn query_storage_accounting(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<StorageAccountingSummaryDto, HentaiError> {
    let rows = query_inventory_rows(library_id, show_r18).await?;
    // Unclassified is not a Catalog kind; exclude from catalog_entry_count (GLOSSARY).
    let catalog_entry_count = rows
        .iter()
        .filter(|row| row.resource_kind != UNCLASSIFIED_KIND)
        .map(|row| i64::try_from(row.catalog_entry_ids.len()).unwrap_or(i64::MAX))
        .sum();
    let resource_count = i64::try_from(rows.len()).unwrap_or(i64::MAX);
    let file_count: i64 = rows.iter().map(|r| r.file_count).sum();
    let image_page_count: i64 = rows.iter().map(|r| r.image_page_count).sum();
    let mut resource_total_size_known = 0_i64;
    let mut resource_total_size_unknown_count = 0_i64;
    for row in &rows {
        match row.known_size {
            Some(size) => resource_total_size_known += size,
            None => resource_total_size_unknown_count += 1,
        }
    }
    Ok(StorageAccountingSummaryDto {
        scope_library_id: library_id.map(str::to_owned),
        catalog_entry_count,
        resource_count,
        file_count,
        image_page_count,
        resource_total_size_known,
        resource_total_size_unknown_count,
    })
}

/// Catalog-only inventory rows (deduped Resources); never touches [`ResourceAccess`].
///
/// # Errors
/// Returns DB failures while loading inventory lines.
pub async fn query_inventory(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<InventoryRowDto>, HentaiError> {
    query_inventory_rows(library_id, show_r18).await
}

async fn query_inventory_rows(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<InventoryRowDto>, HentaiError> {
    let comics = load_comic_inventory_lines(library_id, show_r18).await?;
    let image_sets = load_image_set_inventory_lines(library_id).await?;
    let unclassified = load_unclassified_inventory_lines(library_id).await?;
    Ok(merge_inventory_lines(comics, image_sets, unclassified))
}

struct ComicInventoryLine {
    dedupe_key: String,
    location_key: String,
    library_id: String,
    resource_type: String,
    catalog_id: String,
    file_count: i64,
    image_page_count: i64,
    known_size: Option<i64>,
}

struct ImageSetInventoryLine {
    image_set_id: String,
    location_key: String,
    library_id: String,
    file_count: i64,
    image_page_count: i64,
    known_size: Option<i64>,
}

struct UnclassifiedInventoryLine {
    relative_path: String,
    location_key: String,
    library_id: String,
    kind: String,
    known_size: Option<i64>,
}

async fn load_comic_inventory_lines(
    library_id: Option<&str>,
    show_r18: bool,
) -> Result<Vec<ComicInventoryLine>, HentaiError> {
    let db = connection()?;
    let mut sql = String::from(
        "SELECT c.comic_id, c.library_id, c.path, c.resource_type, c.resource_size,
            l.kind AS library_kind, m.page_count,
            o.accessibility, o.observed_size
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
    if !show_r18 {
        sql.push_str(" AND (m.content_rating IS NULL OR m.content_rating != 'r18')");
    }
    if let Some(library_id) = library_id {
        sql.push_str(" AND c.library_id = ?");
        values.push(library_id.into());
    }
    sql.push_str(" ORDER BY c.comic_id ASC");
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
            let comic_id: String = row.try_get("", "comic_id").map_err(|e| map_db_err(&e))?;
            let library_id: String = row.try_get("", "library_id").map_err(|e| map_db_err(&e))?;
            let path: String = row.try_get("", "path").map_err(|e| map_db_err(&e))?;
            let resource_type: String = row
                .try_get("", "resource_type")
                .map_err(|e| map_db_err(&e))?;
            let resource_size: i64 = row
                .try_get("", "resource_size")
                .map_err(|e| map_db_err(&e))?;
            let library_kind: String = row
                .try_get("", "library_kind")
                .map_err(|e| map_db_err(&e))?;
            let page_count: i32 = row.try_get("", "page_count").map_err(|e| map_db_err(&e))?;
            let accessibility: Option<String> = row
                .try_get("", "accessibility")
                .map_err(|e| map_db_err(&e))?;
            let observed_size: Option<i64> = row
                .try_get("", "observed_size")
                .map_err(|e| map_db_err(&e))?;
            let location_key = comic_location_key(&library_kind, &path);
            let dedupe_key = format!("comic:{location_key}");
            Ok(ComicInventoryLine {
                dedupe_key,
                location_key,
                library_id,
                resource_type: resource_type.clone(),
                catalog_id: comic_id,
                file_count: comic_file_count(&resource_type, page_count),
                image_page_count: i64::from(page_count.max(0)),
                known_size: resolve_comic_size(
                    accessibility.as_deref(),
                    observed_size,
                    resource_size,
                ),
            })
        })
        .collect()
}

async fn load_image_set_inventory_lines(
    library_id: Option<&str>,
) -> Result<Vec<ImageSetInventoryLine>, HentaiError> {
    let db = connection()?;
    // ADR-0071: archive carriers removed; only root loose Image set images remain catalogued.
    let mut sql = String::from(
        "SELECT s.image_set_id, s.library_id, s.relative_path, l.root_path,
            (SELECT COUNT(*) FROM image_set_images i
                WHERE i.image_set_id = s.image_set_id AND i.carrier_kind = 'loose') AS loose_files,
            (SELECT COUNT(*) FROM image_set_images i
                WHERE i.image_set_id = s.image_set_id) AS image_pages,
            o.accessibility, o.observed_size
        FROM image_sets s
        JOIN libraries l ON l.library_id = s.library_id
        LEFT JOIN media_observations o
            ON o.resource_key = 'image_set:' || s.image_set_id AND o.library_id = s.library_id
        WHERE l.kind = 'local' AND l.catalog_kind = ? AND s.deleted_at IS NULL",
    );
    let mut values: Vec<sea_orm::Value> = vec![IMAGE_SET_CATALOG.into()];
    if let Some(library_id) = library_id {
        sql.push_str(" AND s.library_id = ?");
        values.push(library_id.into());
    }
    sql.push_str(" ORDER BY s.image_set_id ASC");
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
            let image_set_id: String = row
                .try_get("", "image_set_id")
                .map_err(|e| map_db_err(&e))?;
            let library_id: String = row.try_get("", "library_id").map_err(|e| map_db_err(&e))?;
            let relative_path: String = row
                .try_get("", "relative_path")
                .map_err(|e| map_db_err(&e))?;
            let root_path: String = row.try_get("", "root_path").map_err(|e| map_db_err(&e))?;
            let loose_files: i64 = row.try_get("", "loose_files").map_err(|e| map_db_err(&e))?;
            let image_pages: i64 = row.try_get("", "image_pages").map_err(|e| map_db_err(&e))?;
            let accessibility: Option<String> = row
                .try_get("", "accessibility")
                .map_err(|e| map_db_err(&e))?;
            let observed_size: Option<i64> = row
                .try_get("", "observed_size")
                .map_err(|e| map_db_err(&e))?;
            let location_key = image_set_location_key(&root_path, &relative_path);
            Ok(ImageSetInventoryLine {
                image_set_id,
                location_key,
                library_id,
                file_count: loose_files,
                image_page_count: image_pages,
                known_size: resolve_observed_size(accessibility.as_deref(), observed_size),
            })
        })
        .collect()
}

async fn load_unclassified_inventory_lines(
    library_id: Option<&str>,
) -> Result<Vec<UnclassifiedInventoryLine>, HentaiError> {
    let db = connection()?;
    let mut sql = String::from(
        "SELECT u.library_id, u.relative_path, u.kind, u.observed_size, l.root_path
         FROM unclassified_resources u
         JOIN libraries l ON l.library_id = u.library_id
         WHERE l.kind = 'local' AND l.catalog_kind = ?",
    );
    let mut values: Vec<sea_orm::Value> = vec![IMAGE_SET_CATALOG.into()];
    if let Some(library_id) = library_id {
        sql.push_str(" AND u.library_id = ?");
        values.push(library_id.into());
    }
    sql.push_str(" ORDER BY u.library_id ASC, u.relative_path ASC");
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
            let library_id: String = row.try_get("", "library_id").map_err(|e| map_db_err(&e))?;
            let relative_path: String = row
                .try_get("", "relative_path")
                .map_err(|e| map_db_err(&e))?;
            let kind: String = row.try_get("", "kind").map_err(|e| map_db_err(&e))?;
            let observed_size: i64 = row
                .try_get("", "observed_size")
                .map_err(|e| map_db_err(&e))?;
            let root_path: String = row.try_get("", "root_path").map_err(|e| map_db_err(&e))?;
            Ok(UnclassifiedInventoryLine {
                relative_path: relative_path.clone(),
                location_key: image_set_location_key(&root_path, &relative_path),
                library_id,
                kind,
                known_size: if observed_size > 0 {
                    Some(observed_size)
                } else {
                    None
                },
            })
        })
        .collect()
}

fn merge_inventory_lines(
    comics: Vec<ComicInventoryLine>,
    image_sets: Vec<ImageSetInventoryLine>,
    unclassified: Vec<UnclassifiedInventoryLine>,
) -> Vec<InventoryRowDto> {
    let mut by_key: HashMap<String, InventoryRowDto> = HashMap::new();

    for line in comics {
        let entry = by_key
            .entry(line.dedupe_key.clone())
            .or_insert_with(|| InventoryRowDto {
                location_key: line.location_key.clone(),
                library_id: line.library_id.clone(),
                resource_kind: "comic".to_string(),
                resource_type: line.resource_type.clone(),
                catalog_entry_ids: Vec::new(),
                known_size: line.known_size,
                file_count: line.file_count,
                image_page_count: line.image_page_count,
            });
        entry.catalog_entry_ids.push(line.catalog_id);
        if let Some(size) = line.known_size {
            entry.known_size = Some(match entry.known_size {
                Some(cur) => cur.max(size),
                None => size,
            });
        }
    }

    let mut image_rows: Vec<InventoryRowDto> = image_sets
        .into_iter()
        .map(|line| InventoryRowDto {
            location_key: line.location_key,
            library_id: line.library_id,
            resource_kind: "image_set".to_string(),
            resource_type: "dir".to_string(),
            catalog_entry_ids: vec![line.image_set_id],
            known_size: line.known_size,
            file_count: line.file_count,
            image_page_count: line.image_page_count,
        })
        .collect();

    let mut unclassified_rows: Vec<InventoryRowDto> = unclassified
        .into_iter()
        .map(|line| InventoryRowDto {
            location_key: line.location_key,
            library_id: line.library_id,
            resource_kind: UNCLASSIFIED_KIND.to_string(),
            resource_type: line.kind,
            catalog_entry_ids: vec![line.relative_path],
            known_size: line.known_size,
            file_count: 1,
            image_page_count: 0,
        })
        .collect();

    let mut comic_rows: Vec<InventoryRowDto> = by_key.into_values().collect();
    comic_rows.append(&mut image_rows);
    comic_rows.append(&mut unclassified_rows);
    comic_rows.sort_by(|a, b| {
        a.resource_kind
            .cmp(&b.resource_kind)
            .then_with(|| a.location_key.cmp(&b.location_key))
    });
    comic_rows
}

fn comic_location_key(library_kind: &str, path: &str) -> String {
    if library_kind == "remote" {
        normalize_remote_location_key(path)
    } else {
        normalize_path_for_key(path)
    }
}

fn image_set_location_key(root_path: &str, relative_path: &str) -> String {
    let root = root_path.trim_end_matches(['/', '\\']);
    let full = if relative_path.is_empty() {
        root.to_string()
    } else {
        format!("{root}/{}", relative_path.replace('\\', "/"))
    };
    normalize_path_for_key(&full)
}

fn comic_file_count(resource_type: &str, page_count: i32) -> i64 {
    if resource_type == "dir" {
        i64::from(page_count.max(0))
    } else {
        1
    }
}

fn resolve_comic_size(
    accessibility: Option<&str>,
    observed_size: Option<i64>,
    catalog_size: i64,
) -> Option<i64> {
    if accessibility == Some("accessible") {
        if let Some(size) = observed_size.filter(|s| *s > 0) {
            return Some(size);
        }
    }
    if catalog_size > 0 {
        return Some(catalog_size);
    }
    None
}

fn resolve_observed_size(accessibility: Option<&str>, observed_size: Option<i64>) -> Option<i64> {
    if accessibility == Some("accessible") {
        if let Some(size) = observed_size.filter(|s| *s > 0) {
            return Some(size);
        }
    }
    None
}
