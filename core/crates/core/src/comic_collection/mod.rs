//! Comic user collections — catalog-only ordered Comic memberships (ADR-0076).

use std::collections::HashSet;

use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, EntityTrait, QueryFilter, QueryOrder, Set,
    TransactionTrait,
};
use sha1::{Digest, Sha1};

use crate::comic::visibility::visible_comic_sql;
use crate::db::{connection, map_db_err};
use crate::entity::{comic_collection_members, comic_collections, libraries};
use crate::error::HentaiError;
use crate::library::is_image_set_catalog;
use crate::library_write::with_library_write;
use crate::util::millis_now;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ComicCollectionDto {
    pub collection_id: String,
    pub library_id: String,
    pub name: String,
    pub member_comic_ids: Vec<String>,
}

#[must_use]
pub fn comic_collection_id(library_id: &str, name: &str, millis: i64) -> String {
    let mut hasher = Sha1::new();
    hasher.update(format!("comic_collection:{library_id}:{millis}:{name}").as_bytes());
    format!("{:x}", hasher.finalize())
}

/// List collections in a Comic library (visible members only).
///
/// # Errors
/// Returns DB failures or when `library_id` is not a Comic library.
pub async fn list_comic_collections(
    library_id: &str,
) -> Result<Vec<ComicCollectionDto>, HentaiError> {
    let db = connection()?;
    require_comic_library(&db, library_id).await?;
    let rows = comic_collections::Entity::find()
        .filter(comic_collections::Column::LibraryId.eq(library_id))
        .order_by_asc(comic_collections::Column::Name)
        .order_by_asc(comic_collections::Column::CollectionId)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut out = Vec::with_capacity(rows.len());
    for row in rows {
        let member_comic_ids = load_visible_member_ids(&db, &row.collection_id).await?;
        out.push(ComicCollectionDto {
            collection_id: row.collection_id,
            library_id: row.library_id,
            name: row.name,
            member_comic_ids,
        });
    }
    Ok(out)
}

/// Load one collection with visible member ids.
///
/// # Errors
/// Returns DB failures, missing collection, or library/collection mismatch.
pub async fn get_comic_collection(
    library_id: &str,
    collection_id: &str,
) -> Result<ComicCollectionDto, HentaiError> {
    let db = connection()?;
    let row = require_collection(&db, library_id, collection_id).await?;
    let member_comic_ids = load_visible_member_ids(&db, collection_id).await?;
    Ok(ComicCollectionDto {
        collection_id: row.collection_id,
        library_id: row.library_id,
        name: row.name,
        member_comic_ids,
    })
}

/// Create an empty collection; blank names become a timestamped default.
///
/// # Errors
/// Returns DB failures, write-lock contention, or non-Comic library.
pub async fn create_comic_collection(
    library_id: &str,
    name: &str,
) -> Result<ComicCollectionDto, HentaiError> {
    let now = millis_now();
    let name = resolve_create_name(name, now);
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        require_comic_library(&txn, library_id).await?;
        let collection_id = comic_collection_id(library_id, &name, now);
        let row = comic_collections::ActiveModel {
            collection_id: Set(collection_id.clone()),
            library_id: Set(library_id.to_string()),
            name: Set(name.clone()),
        };
        row.insert(&txn).await.map_err(|e| map_db_err(&e))?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(ComicCollectionDto {
            collection_id,
            library_id: library_id.to_string(),
            name,
            member_comic_ids: Vec::new(),
        })
    })
    .await
}

/// Rename a collection; name must be non-empty after trim.
///
/// # Errors
/// Returns validation, missing collection, or DB / write-lock failures.
pub async fn rename_comic_collection(
    library_id: &str,
    collection_id: &str,
    name: &str,
) -> Result<(), HentaiError> {
    let name = require_name(name)?;
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let row = require_collection(&txn, library_id, collection_id).await?;
        let mut active: comic_collections::ActiveModel = row.into();
        active.name = Set(name);
        active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Delete a collection and cascade its membership rows.
///
/// # Errors
/// Returns missing collection or DB / write-lock failures.
pub async fn delete_comic_collection(
    library_id: &str,
    collection_id: &str,
) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_collection(&txn, library_id, collection_id).await?;
        comic_collections::Entity::delete_by_id(collection_id)
            .exec(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Append Comics to a collection; already-attached ids are skipped.
///
/// # Errors
/// Returns validation (duplicate ids in request, invisible Comic), or DB / write-lock failures.
pub async fn add_comic_collection_members(
    library_id: &str,
    collection_id: &str,
    comic_ids: &[String],
) -> Result<(), HentaiError> {
    if comic_ids.is_empty() {
        return Ok(());
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_collection(&txn, library_id, collection_id).await?;
        let existing = load_member_ids(&txn, collection_id).await?;
        let existing_set: HashSet<&str> = existing.iter().map(String::as_str).collect();
        let mut seen = HashSet::new();
        let mut to_insert = Vec::new();
        for id in comic_ids {
            require_library_comic(&txn, library_id, id).await?;
            if !seen.insert(id.as_str()) {
                return Err(HentaiError::validation(format!("合集成员重复: {id}")));
            }
            // Idempotent for already-attached members; only reject duplicates in the request.
            if existing_set.contains(id.as_str()) {
                continue;
            }
            to_insert.push(id.clone());
        }
        let mut next = comic_collection_members::Entity::find()
            .filter(comic_collection_members::Column::CollectionId.eq(collection_id))
            .order_by_desc(comic_collection_members::Column::SortOrder)
            .one(&txn)
            .await
            .map_err(|e| map_db_err(&e))?
            .map_or(0, |row| row.sort_order.saturating_add(1));
        for id in to_insert {
            let row = comic_collection_members::ActiveModel {
                collection_id: Set(collection_id.to_string()),
                comic_id: Set(id),
                sort_order: Set(next),
            };
            row.insert(&txn).await.map_err(|e| map_db_err(&e))?;
            next = next.saturating_add(1);
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Remove membership rows for the given Comic ids (no-op for unknown ids).
///
/// # Errors
/// Returns missing collection or DB / write-lock failures.
pub async fn remove_comic_collection_members(
    library_id: &str,
    collection_id: &str,
    comic_ids: &[String],
) -> Result<(), HentaiError> {
    if comic_ids.is_empty() {
        return Ok(());
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_collection(&txn, library_id, collection_id).await?;
        comic_collection_members::Entity::delete_many()
            .filter(comic_collection_members::Column::CollectionId.eq(collection_id))
            .filter(comic_collection_members::Column::ComicId.is_in(comic_ids.to_vec()))
            .exec(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Authoritative full membership reorder: `ordered_ids` must list every current member exactly once.
///
/// # Errors
/// Returns validation when the list is incomplete/duplicated, or DB / write-lock failures.
pub async fn reorder_comic_collection_members(
    library_id: &str,
    collection_id: &str,
    ordered_ids: &[String],
) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_collection(&txn, library_id, collection_id).await?;
        let members = comic_collection_members::Entity::find()
            .filter(comic_collection_members::Column::CollectionId.eq(collection_id))
            .all(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
        if ordered_ids.len() != members.len() {
            return Err(HentaiError::validation(
                "排序列表必须包含该合集的全部成员且数量一致".to_string(),
            ));
        }
        let known: HashSet<&str> = members.iter().map(|row| row.comic_id.as_str()).collect();
        let mut seen = HashSet::new();
        for id in ordered_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!("漫画不属于该合集: {id}")));
            }
            if !seen.insert(id.as_str()) {
                return Err(HentaiError::validation(format!("排序列表含重复漫画: {id}")));
            }
        }
        let by_id: std::collections::HashMap<&str, &comic_collection_members::Model> = members
            .iter()
            .map(|row| (row.comic_id.as_str(), row))
            .collect();
        for (sort_order, id) in ordered_ids.iter().enumerate() {
            let row = by_id[id.as_str()];
            let mut active: comic_collection_members::ActiveModel = (*row).clone().into();
            active.sort_order = Set(crate::util::usize_to_i64(sort_order));
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

fn resolve_create_name(name: &str, now_ms: i64) -> String {
    let trimmed = name.trim();
    if trimmed.is_empty() {
        format!("合集-{now_ms}")
    } else {
        trimmed.to_string()
    }
}

fn require_name(name: &str) -> Result<String, HentaiError> {
    let trimmed = name.trim();
    if trimmed.is_empty() {
        return Err(HentaiError::validation("合集名称不能为空".to_string()));
    }
    Ok(trimmed.to_string())
}

async fn require_comic_library<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
) -> Result<(), HentaiError> {
    let row = libraries::Entity::find_by_id(library_id.to_string())
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation(format!("Library 不存在: {library_id}")))?;
    if is_image_set_catalog(&row.catalog_kind) {
        return Err(HentaiError::validation(
            "Comic user collections 仅适用于漫画库".to_string(),
        ));
    }
    Ok(())
}

async fn require_collection<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    collection_id: &str,
) -> Result<comic_collections::Model, HentaiError> {
    require_comic_library(db, library_id).await?;
    let row = comic_collections::Entity::find_by_id(collection_id.to_string())
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation(format!("合集不存在: {collection_id}")))?;
    if row.library_id != library_id {
        return Err(HentaiError::validation("合集不属于该 Library".to_string()));
    }
    Ok(row)
}

async fn require_library_comic<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    comic_id: &str,
) -> Result<(), HentaiError> {
    let visible = visible_comic_sql("c");
    let rows = db
        .query_all(sea_orm::Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT 1 FROM comics c WHERE c.comic_id = ? AND c.library_id = ? AND {visible} LIMIT 1"
            ),
            [
                sea_orm::Value::String(Some(Box::new(comic_id.to_string()))),
                sea_orm::Value::String(Some(Box::new(library_id.to_string()))),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    if rows.is_empty() {
        return Err(HentaiError::validation(format!(
            "漫画不属于该 Library 或不可见: {comic_id}"
        )));
    }
    Ok(())
}

async fn load_member_ids<C: ConnectionTrait>(
    db: &C,
    collection_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let rows = comic_collection_members::Entity::find()
        .filter(comic_collection_members::Column::CollectionId.eq(collection_id))
        .order_by_asc(comic_collection_members::Column::SortOrder)
        .order_by_asc(comic_collection_members::Column::ComicId)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(rows.into_iter().map(|row| row.comic_id).collect())
}

/// Browse-facing membership: hide Comic trash while retaining DB rows until purge (ADR-0076).
async fn load_visible_member_ids<C: ConnectionTrait>(
    db: &C,
    collection_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let visible = visible_comic_sql("c");
    let rows = db
        .query_all(sea_orm::Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT m.comic_id FROM comic_collection_members m
                 JOIN comics c ON c.comic_id = m.comic_id
                 WHERE m.collection_id = ? AND {visible}
                 ORDER BY m.sort_order ASC, m.comic_id ASC"
            ),
            [sea_orm::Value::String(Some(Box::new(
                collection_id.to_string(),
            )))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| row.try_get("", "comic_id").map_err(|e| map_db_err(&e)))
        .collect()
}
