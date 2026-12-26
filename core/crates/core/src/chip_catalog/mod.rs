//! Stable, globally shared metadata classifications. Author, Language and Series
//! retain their own owners; legacy named facets are compatibility views.

mod operations;
mod owners;
pub use owners::*;
pub mod exchange;
pub use exchange::{export_dictionary, import_dictionary};
pub mod scraping;
pub mod selection;

use sea_orm::{ConnectionTrait, DatabaseBackend, QueryResult, Statement, TransactionTrait, Value};
use serde::{Deserialize, Serialize};

use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
pub use operations::*;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChipCatalog {
    pub id: i64,
    pub semantic: Option<String>,
    pub name: String,
    pub icon: String,
    pub color: String,
    pub sort_order: i64,
    pub visible: bool,
    pub single_select: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChipAlias {
    pub name: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MetadataChip {
    pub id: i64,
    pub catalog_id: i64,
    pub name: String,
    pub description: String,
    pub aliases: Vec<ChipAlias>,
    pub comic_ids: Vec<String>,
    pub artwork_ids: Vec<String>,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize)]
pub enum MetadataChipSort {
    Name,
    Usage,
}

pub(super) fn sql(query: &str, values: Vec<Value>) -> Statement {
    Statement::from_sql_and_values(DatabaseBackend::Sqlite, query, values)
}

pub(super) async fn rows(
    db: &impl ConnectionTrait,
    query: &str,
    values: Vec<Value>,
) -> Result<Vec<QueryResult>, HentaiError> {
    db.query_all(sql(query, values))
        .await
        .map_err(|e| map_db_err(&e))
}

pub(super) async fn execute(
    db: &impl ConnectionTrait,
    query: &str,
    values: Vec<Value>,
) -> Result<(), HentaiError> {
    db.execute(sql(query, values))
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

pub(super) fn column<T: sea_orm::TryGetable>(
    row: &QueryResult,
    name: &str,
) -> Result<T, HentaiError> {
    row.try_get("", name)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}

pub(super) fn name(value: &str) -> Result<String, HentaiError> {
    let value = value.trim();
    if value.is_empty() {
        return Err(HentaiError::validation("name cannot be empty"));
    }
    Ok(value.to_owned())
}

pub(super) async fn catalogs_in(
    db: &impl ConnectionTrait,
) -> Result<Vec<ChipCatalog>, HentaiError> {
    rows(
        db,
        "SELECT * FROM chip_catalogs ORDER BY sort_order,id",
        vec![],
    )
    .await?
    .iter()
    .map(|r| {
        Ok(ChipCatalog {
            id: column(r, "id")?,
            semantic: column(r, "semantic")?,
            name: column(r, "name")?,
            icon: column(r, "icon")?,
            color: column(r, "color")?,
            sort_order: column(r, "sort_order")?,
            visible: column(r, "visible")?,
            single_select: column(r, "single_select")?,
        })
    })
    .collect()
}

pub(super) async fn catalog_in(
    db: &impl ConnectionTrait,
    id: i64,
) -> Result<ChipCatalog, HentaiError> {
    catalogs_in(db)
        .await?
        .into_iter()
        .find(|c| c.id == id)
        .ok_or_else(|| HentaiError::validation("catalog not found"))
}

pub(super) async fn strings(
    db: &impl ConnectionTrait,
    query: &str,
    values: Vec<Value>,
) -> Result<Vec<String>, HentaiError> {
    rows(db, query, values)
        .await?
        .iter()
        .map(|r| column(r, "value"))
        .collect()
}

pub(super) async fn chips_in(
    db: &impl ConnectionTrait,
    catalog: Option<i64>,
) -> Result<Vec<MetadataChip>, HentaiError> {
    let mut chips = Vec::new();
    for r in rows(
        db,
        "SELECT * FROM metadata_chips WHERE ? IS NULL OR catalog_id=? ORDER BY name,id",
        vec![catalog.into(), catalog.into()],
    )
    .await?
    {
        let id: i64 = column(&r, "id")?;
        chips.push(MetadataChip {
            id, catalog_id: column(&r,"catalog_id")?, name: column(&r,"name")?, description: column(&r,"description")?,
            aliases: strings(db,"SELECT name AS value FROM chip_aliases WHERE chip_id=? ORDER BY name",vec![id.into()]).await?.into_iter().map(|name|ChipAlias{name}).collect(),
            comic_ids: strings(db,"SELECT j.comic_id AS value FROM comic_chips j JOIN comics c ON c.comic_id=j.comic_id WHERE j.chip_id=? AND c.deleted_at IS NULL ORDER BY j.comic_id",vec![id.into()]).await?,
            artwork_ids: strings(db,"SELECT j.artwork_id AS value FROM artwork_chips j JOIN artworks a ON a.artwork_id=j.artwork_id JOIN image_sets s ON s.image_set_id=a.image_set_id WHERE j.chip_id=? AND a.trashed=0 AND s.deleted_at IS NULL ORDER BY j.artwork_id",vec![id.into()]).await?,
        });
    }
    Ok(chips)
}

/// List global catalog configuration, including hidden catalogs.
/// # Errors
/// Returns database failures.
pub async fn list_chip_catalogs() -> Result<Vec<ChipCatalog>, HentaiError> {
    catalogs_in(&connection()?).await
}

/// List chips and visible associations; unused entries remain present.
/// # Errors
/// Returns database failures.
pub async fn list_metadata_chips(
    catalog_id: Option<i64>,
) -> Result<Vec<MetadataChip>, HentaiError> {
    chips_in(&connection()?, catalog_id).await
}

/// Sort the global dictionary by exact name or visible usage and optionally
/// select unused entries. This does not alter identities or associations.
/// # Errors
/// Returns database failures.
pub async fn query_metadata_chips(
    catalog_id: Option<i64>,
    sort: MetadataChipSort,
    unused_only: bool,
) -> Result<Vec<MetadataChip>, HentaiError> {
    let mut chips = list_metadata_chips(catalog_id).await?;
    if unused_only {
        chips.retain(|c| c.comic_ids.is_empty() && c.artwork_ids.is_empty());
    }
    chips.sort_by(|a, b| {
        let usage = match sort {
            MetadataChipSort::Name => std::cmp::Ordering::Equal,
            MetadataChipSort::Usage => (b.comic_ids.len() + b.artwork_ids.len())
                .cmp(&(a.comic_ids.len() + a.artwork_ids.len())),
        };
        usage
            .then_with(|| a.name.cmp(&b.name))
            .then_with(|| a.id.cmp(&b.id))
    });
    Ok(chips)
}

/// Atomically reorder the complete catalog list, including hidden catalogs.
/// # Errors
/// Rejects missing or duplicate IDs and database failures.
pub async fn reorder_chip_catalogs(catalog_ids: Vec<i64>) -> Result<(), HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let old = catalogs_in(&txn).await?;
    let actual = old
        .iter()
        .map(|c| c.id)
        .collect::<std::collections::BTreeSet<_>>();
    if catalog_ids.len() != actual.len()
        || catalog_ids
            .iter()
            .copied()
            .collect::<std::collections::BTreeSet<_>>()
            != actual
    {
        return Err(HentaiError::validation(
            "reorder requires every catalog exactly once",
        ));
    }
    let mut changed = false;
    for (index, id) in catalog_ids.iter().enumerate() {
        let order =
            i64::try_from(index).map_err(|_| HentaiError::validation("too many catalogs"))?;
        if old.iter().any(|c| c.id == *id && c.sort_order != order) {
            execute(
                &txn,
                "UPDATE chip_catalogs SET sort_order=? WHERE id=?",
                vec![order.into(), (*id).into()],
            )
            .await?;
            changed = true;
        }
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    if changed {
        crate::revision::notify_committed();
    }
    Ok(())
}

/// Resolve a persisted legacy filter using its original category and exact name.
/// # Errors
/// Returns validation for an unknown semantic or database failures.
pub async fn resolve_legacy_chip(
    semantic: String,
    legacy_name: String,
) -> Result<Option<i64>, HentaiError> {
    if !["Character", "Parody", "Tag"].contains(&semantic.as_str()) {
        return Err(HentaiError::validation("unknown built-in semantic"));
    }
    rows(&connection()?,"SELECT m.id FROM metadata_chips m JOIN chip_catalogs c ON c.id=m.catalog_id WHERE c.semantic=? AND m.name=?",vec![semantic.into(),legacy_name.trim().into()]).await?.first().map(|r|column(r,"id")).transpose()
}

/// Set one Comic category lock without changing any association or other lock.
/// # Errors
/// Returns validation for missing identities or database failures.
pub async fn set_comic_chip_lock(
    comic_id: String,
    catalog_id: i64,
    locked: bool,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    catalog_in(&txn, catalog_id).await?;
    if rows(
        &txn,
        "SELECT comic_id FROM comics WHERE comic_id=?",
        vec![comic_id.clone().into()],
    )
    .await?
    .is_empty()
    {
        return Err(HentaiError::validation("Comic not found"));
    }
    let was_locked = !rows(
        &txn,
        "SELECT 1 FROM comic_chip_locks WHERE comic_id=? AND catalog_id=?",
        vec![comic_id.clone().into(), catalog_id.into()],
    )
    .await?
    .is_empty();
    if locked != was_locked {
        if locked {
            execute(
                &txn,
                "INSERT INTO comic_chip_locks VALUES(?,?)",
                vec![comic_id.into(), catalog_id.into()],
            )
            .await?;
        } else {
            execute(
                &txn,
                "DELETE FROM comic_chip_locks WHERE comic_id=? AND catalog_id=?",
                vec![comic_id.into(), catalog_id.into()],
            )
            .await?;
        }
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    if locked != was_locked {
        crate::revision::notify_committed();
    }
    Ok(())
}

/// Create a custom catalog. Only migrations can initialize built-in semantics.
/// # Errors
/// Returns validation or database failures.
pub async fn create_chip_catalog(display_name: String) -> Result<ChipCatalog, HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    execute(&txn,"INSERT INTO chip_catalogs(name,sort_order) SELECT ?,COALESCE(MAX(sort_order),-1)+1 FROM chip_catalogs",vec![name(&display_name)?.into()]).await?;
    let r = rows(&txn, "SELECT last_insert_rowid() AS id", vec![]).await?;
    let created = catalog_in(&txn, column(&r[0], "id")?).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(created)
}

/// Update configuration atomically; changing to single-select rejects conflicts.
/// # Errors
/// Returns validation, conflict or database failures.
pub async fn update_chip_catalog(catalog: ChipCatalog) -> Result<(), HentaiError> {
    resolve_catalog_update(catalog, vec![]).await
}

/// Apply an explicit keep choice per conflict in the configuration transaction.
/// # Errors
/// Rejects missing, duplicate or stale choices and invalid settings.
pub async fn resolve_catalog_update(
    catalog: ChipCatalog,
    singles: Vec<ChipSingleResolution>,
) -> Result<(), HentaiError> {
    crate::library_write::with_library_write(||async {
        let db=connection()?; let txn=db.begin().await.map_err(|e|map_db_err(&e))?;
        let old=catalog_in(&txn,catalog.id).await?;
        if old.semantic!=catalog.semantic { return Err(HentaiError::validation("immutable semantic")); }
        if !singles.is_empty() {
            let conflicts=catalog_conflicts(&txn,&catalog).await?;
            if conflicts.len()!=singles.len(){return Err(HentaiError::validation("stale single choices"));}
            let captured=capture_all(&txn).await?;
            for conflict in conflicts {
                let keep=singles.iter().find(|r|r.catalog_id==catalog.id && r.owner_kind==conflict.owner_kind && r.owner_id==conflict.owner_id && conflict.chip_ids.contains(&r.keep_chip_id)).ok_or_else(||HentaiError::validation("missing keep choice"))?;
                let (table,owner)=if conflict.owner_kind=="Comic" {("comic_chips","comic_id")} else {("artwork_chips","artwork_id")};
                execute(&txn,&format!("DELETE FROM {table} WHERE {owner}=? AND chip_id<>? AND chip_id IN (SELECT id FROM metadata_chips WHERE catalog_id=?)"),vec![conflict.owner_id.into(),keep.keep_chip_id.into(),catalog.id.into()]).await?;
            }
            refresh(&txn,captured).await?;
        }
        if catalog.single_select {
            validate_single(&txn,catalog.id).await?;
        }
        execute(&txn,"UPDATE chip_catalogs SET name=?,icon=?,color=?,sort_order=?,visible=?,single_select=? WHERE id=?",vec![name(&catalog.name)?.into(),catalog.icon.into(),catalog.color.into(),catalog.sort_order.into(),catalog.visible.into(),catalog.single_select.into(),catalog.id.into()]).await?;
        txn.commit().await.map_err(|e|map_db_err(&e))?;
        crate::revision::notify_committed(); Ok(())
    }).await
}

/// List every resource that would conflict with this catalog's single selection.
/// Configuration previews never mutate persisted values or truncate associations.
/// # Errors
/// Returns validation for an unknown or changed semantic, or database failures.
pub async fn preview_chip_catalog_update(
    catalog: ChipCatalog,
) -> Result<Vec<ChipSingleConflict>, HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let old = catalog_in(&txn, catalog.id).await?;
    name(&catalog.name)?;
    if old.semantic != catalog.semantic {
        return Err(HentaiError::validation("immutable semantic"));
    }
    catalog_conflicts(&txn, &catalog).await
}

async fn catalog_conflicts(
    txn: &impl ConnectionTrait,
    catalog: &ChipCatalog,
) -> Result<Vec<ChipSingleConflict>, HentaiError> {
    let mut conflicts = Vec::new();
    if catalog.single_select {
        for (kind, table, owner) in [
            ("Comic", "comic_chips", "comic_id"),
            ("Artwork", "artwork_chips", "artwork_id"),
        ] {
            let owners=strings(txn,&format!("SELECT j.{owner} AS value FROM {table} j JOIN metadata_chips m ON m.id=j.chip_id WHERE m.catalog_id=? GROUP BY j.{owner} HAVING COUNT(*)>1 ORDER BY j.{owner}"),vec![catalog.id.into()]).await?;
            for owner_id in owners {
                let chip_ids=rows(txn,&format!("SELECT j.chip_id AS id FROM {table} j JOIN metadata_chips m ON m.id=j.chip_id WHERE m.catalog_id=? AND j.{owner}=? ORDER BY j.chip_id"),vec![catalog.id.into(),owner_id.clone().into()]).await?.iter().map(|r|column(r,"id")).collect::<Result<Vec<_>,_>>()?;
                conflicts.push(ChipSingleConflict {
                    owner_kind: kind.into(),
                    owner_id,
                    catalog_id: catalog.id,
                    chip_ids,
                });
            }
        }
    }
    Ok(conflicts)
}

pub(super) async fn validate_single(
    db: &impl ConnectionTrait,
    catalog: i64,
) -> Result<(), HentaiError> {
    for (table, owner) in [("comic_chips", "comic_id"), ("artwork_chips", "artwork_id")] {
        if !rows(db,&format!("SELECT j.{owner} FROM {table} j JOIN metadata_chips m ON m.id=j.chip_id WHERE m.catalog_id=? GROUP BY j.{owner} HAVING COUNT(*)>1"),vec![catalog.into()]).await?.is_empty() {
            return Err(HentaiError::validation("single-select conflict"));
        }
    }
    Ok(())
}

/// Create a chip. Exact names are unique only within its catalog.
/// # Errors
/// Returns validation or database failures.
pub async fn create_metadata_chip(
    catalog_id: i64,
    display_name: String,
    description: String,
    aliases: Vec<ChipAlias>,
) -> Result<MetadataChip, HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    catalog_in(&txn, catalog_id).await?;
    execute(
        &txn,
        "INSERT INTO metadata_chips(catalog_id,name,description) VALUES(?,?,?)",
        vec![
            catalog_id.into(),
            name(&display_name)?.into(),
            description.into(),
        ],
    )
    .await?;
    let r = rows(&txn, "SELECT last_insert_rowid() AS id", vec![]).await?;
    let id: i64 = column(&r[0], "id")?;
    for alias in aliases {
        execute(
            &txn,
            "INSERT OR IGNORE INTO chip_aliases VALUES(?,?)",
            vec![id.into(), name(&alias.name)?.into()],
        )
        .await?;
    }
    let created = chips_in(&txn, Some(catalog_id))
        .await?
        .into_iter()
        .find(|c| c.id == id)
        .ok_or_else(|| HentaiError::validation("created chip missing"))?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(created)
}

/// Update name, description and aliases without changing identity or membership.
/// Name collisions require the explicit merge operation.
/// # Errors
/// Returns validation, uniqueness or database failures.
pub async fn update_metadata_chip(
    id: i64,
    display_name: String,
    description: String,
    aliases: Vec<ChipAlias>,
) -> Result<(), HentaiError> {
    crate::library_write::with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let old = chips_in(&txn, None)
            .await?
            .into_iter()
            .find(|c| c.id == id)
            .ok_or_else(|| HentaiError::validation("chip not found"))?;
        let captured = capture_all(&txn).await?;
        execute(
            &txn,
            "UPDATE metadata_chips SET name=?,description=? WHERE id=?",
            vec![name(&display_name)?.into(), description.into(), id.into()],
        )
        .await?;
        execute(
            &txn,
            "DELETE FROM chip_aliases WHERE chip_id=?",
            vec![id.into()],
        )
        .await?;
        for alias in aliases
            .into_iter()
            .chain((old.name != display_name.trim()).then_some(ChipAlias { name: old.name }))
        {
            execute(
                &txn,
                "INSERT OR IGNORE INTO chip_aliases VALUES(?,?)",
                vec![id.into(), name(&alias.name)?.into()],
            )
            .await?;
        }
        refresh(&txn, captured).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

pub(super) async fn capture_all(
    db: &impl ConnectionTrait,
) -> Result<Vec<(String, crate::resource_metadata::MetadataSnapshot)>, HentaiError> {
    let mut captured = Vec::new();
    for id in strings(
        db,
        "SELECT comic_id AS value FROM comics ORDER BY comic_id",
        vec![],
    )
    .await?
    {
        if let Some(snapshot) = crate::resource_metadata::capture_before_in(db, &id).await? {
            captured.push((id, snapshot));
        }
    }
    Ok(captured)
}

pub(super) async fn refresh(
    db: &sea_orm::DatabaseTransaction,
    captured: Vec<(String, crate::resource_metadata::MetadataSnapshot)>,
) -> Result<(), HentaiError> {
    execute(db, "DELETE FROM image_set_chips", vec![]).await?;
    execute(db,"INSERT OR IGNORE INTO image_set_chips SELECT a.image_set_id,j.chip_id FROM artwork_chips j JOIN artworks a ON a.artwork_id=j.artwork_id WHERE a.trashed=0",vec![]).await?;
    crate::resource_metadata::record_affected_in(db, captured).await?;
    crate::search::reindex_all_search_docs(db).await
}

#[derive(Debug, Serialize)]
pub struct ChipResource {
    pub kind: String,
    pub id: String,
    pub title: String,
    pub library_id: String,
    pub image_set_id: Option<String>,
}

/// Navigation targets for a chip, respecting trash and rating visibility.
/// # Errors
/// Returns database failures.
pub async fn chip_resources(
    chip_id: i64,
    show_r18: bool,
) -> Result<Vec<ChipResource>, HentaiError> {
    rows(
        &connection()?,
        "SELECT 'Comic' AS kind,c.comic_id AS id,m.title,c.library_id,NULL AS image_set_id
 FROM comic_chips j JOIN comics c USING(comic_id) JOIN comic_meta m USING(comic_id)
 WHERE j.chip_id=? AND c.deleted_at IS NULL AND (? OR m.content_rating<>'r18')
 UNION ALL SELECT 'Artwork',a.artwork_id,a.title,a.library_id,a.image_set_id
 FROM artwork_chips j JOIN artworks a USING(artwork_id) JOIN image_sets s USING(image_set_id)
 WHERE j.chip_id=? AND a.trashed=0 AND s.deleted_at IS NULL ORDER BY title,id",
        vec![chip_id.into(), show_r18.into(), chip_id.into()],
    )
    .await?
    .iter()
    .map(|r| {
        Ok(ChipResource {
            kind: column(r, "kind")?,
            id: column(r, "id")?,
            title: column(r, "title")?,
            library_id: column(r, "library_id")?,
            image_set_id: column(r, "image_set_id")?,
        })
    })
    .collect()
}
