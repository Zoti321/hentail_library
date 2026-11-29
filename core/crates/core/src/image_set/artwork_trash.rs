//! Artwork / Artwork-page trash → restore → purge (ADR-0079 / #681).

use std::collections::{HashMap, HashSet};

use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, EntityTrait, QueryFilter, Set, TransactionTrait,
};

use crate::db::{connection, map_db_err};
use crate::entity::{artwork_pages, artworks, image_set_images};
use crate::error::HentaiError;
use crate::library_write::with_library_write;
use crate::util::millis_now;

use super::dto::CarrierKind;
use super::mutation::{require_mutation_library, resolve_under_root};
use super::workspace::require_set;

pub async fn trash_artworks(library_id: &str, artwork_ids: &[String]) -> Result<(), HentaiError> {
    if artwork_ids.is_empty() {
        return Ok(());
    }
    let now = millis_now();
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let mut touched_sets = HashSet::new();
        for id in artwork_ids {
            let row = require_artwork(&txn, library_id, id).await?;
            if row.trashed {
                continue;
            }
            let image_set_id = row.image_set_id.clone();
            let mut active: artworks::ActiveModel = row.into();
            active.trashed = Set(true);
            active.trashed_at = Set(Some(now));
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
            touched_sets.insert(image_set_id);
        }
        for set_id in &touched_sets {
            super::artwork_facets::refresh_image_set_facet_cache(&txn, set_id).await?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

pub async fn restore_artworks(library_id: &str, artwork_ids: &[String]) -> Result<(), HentaiError> {
    if artwork_ids.is_empty() {
        return Ok(());
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let mut touched_sets = HashSet::new();
        for id in artwork_ids {
            let row = require_artwork(&txn, library_id, id).await?;
            if !row.trashed {
                continue;
            }
            let image_set_id = row.image_set_id.clone();
            let mut active: artworks::ActiveModel = row.into();
            active.trashed = Set(false);
            active.trashed_at = Set(None);
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
            touched_sets.insert(image_set_id);
        }
        for set_id in &touched_sets {
            super::artwork_facets::refresh_image_set_facet_cache(&txn, set_id).await?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Permanent remove of already-trashed Artworks (and their pages). Disk delete requires mutation.
pub async fn purge_artworks(library_id: &str, artwork_ids: &[String]) -> Result<(), HentaiError> {
    if artwork_ids.is_empty() {
        return Ok(());
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let lib = require_mutation_library(&txn, library_id).await?;
        let mut touched_sets = HashSet::new();
        for id in artwork_ids {
            let row = require_artwork(&txn, library_id, id).await?;
            if !row.trashed {
                return Err(HentaiError::validation(format!(
                    "只能永久删除已回收的 Artwork: {id}"
                )));
            }
            touched_sets.insert(row.image_set_id.clone());
            let pages = load_pages(&txn, id).await?;
            let image_ids: Vec<String> = pages.iter().map(|p| p.image_set_image_id.clone()).collect();
            delete_images_on_disk(&txn, &lib.root_path, library_id, &image_ids).await?;
            artworks::Entity::delete_by_id(id)
                .exec(&txn)
                .await
                .map_err(|e| map_db_err(&e))?;
        }
        for set_id in &touched_sets {
            super::artwork_facets::refresh_image_set_facet_cache(&txn, set_id).await?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

pub async fn trash_artwork_pages(
    library_id: &str,
    artwork_id: &str,
    page_image_ids: &[String],
) -> Result<(), HentaiError> {
    if page_image_ids.is_empty() {
        return Ok(());
    }
    let now = millis_now();
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_artwork(&txn, library_id, artwork_id).await?;
        let pages = load_pages(&txn, artwork_id).await?;
        let known: HashSet<&str> = pages.iter().map(|p| p.image_set_image_id.as_str()).collect();
        for id in page_image_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "页面不属于该 Artwork: {id}"
                )));
            }
        }
        let by_id: HashMap<&str, &artwork_pages::Model> = pages
            .iter()
            .map(|p| (p.image_set_image_id.as_str(), p))
            .collect();
        for id in page_image_ids {
            let page = by_id[id.as_str()];
            if page.trashed {
                continue;
            }
            let mut active: artwork_pages::ActiveModel = (*page).clone().into();
            active.trashed = Set(true);
            active.trashed_at = Set(Some(now));
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        // All-pages-trashed hides Artwork from default list without auto Artwork-trash.
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

pub async fn restore_artwork_pages(
    library_id: &str,
    artwork_id: &str,
    page_image_ids: &[String],
) -> Result<(), HentaiError> {
    if page_image_ids.is_empty() {
        return Ok(());
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_artwork(&txn, library_id, artwork_id).await?;
        let pages = load_pages(&txn, artwork_id).await?;
        let known: HashSet<&str> = pages.iter().map(|p| p.image_set_image_id.as_str()).collect();
        for id in page_image_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "页面不属于该 Artwork: {id}"
                )));
            }
        }
        let by_id: HashMap<&str, &artwork_pages::Model> = pages
            .iter()
            .map(|p| (p.image_set_image_id.as_str(), p))
            .collect();
        for id in page_image_ids {
            let page = by_id[id.as_str()];
            if !page.trashed {
                continue;
            }
            let mut active: artwork_pages::ActiveModel = (*page).clone().into();
            active.trashed = Set(false);
            active.trashed_at = Set(None);
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Purge already page-trashed pages. Last page removes the Artwork. Requires mutation for disk.
pub async fn purge_artwork_pages(
    library_id: &str,
    artwork_id: &str,
    page_image_ids: &[String],
) -> Result<(), HentaiError> {
    if page_image_ids.is_empty() {
        return Ok(());
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let artwork = require_artwork(&txn, library_id, artwork_id).await?;
        let _ = require_set(&txn, library_id, &artwork.image_set_id).await?;
        let lib = require_mutation_library(&txn, library_id).await?;
        let pages = load_pages(&txn, artwork_id).await?;
        let by_id: HashMap<&str, &artwork_pages::Model> = pages
            .iter()
            .map(|p| (p.image_set_image_id.as_str(), p))
            .collect();
        for id in page_image_ids {
            let Some(page) = by_id.get(id.as_str()) else {
                return Err(HentaiError::validation(format!(
                    "页面不属于该 Artwork: {id}"
                )));
            };
            if !page.trashed {
                return Err(HentaiError::validation(format!(
                    "只能永久删除已回收的页面: {id}"
                )));
            }
        }
        delete_images_on_disk(&txn, &lib.root_path, library_id, page_image_ids).await?;
        let remaining = load_pages(&txn, artwork_id).await?;
        if remaining.is_empty() {
            artworks::Entity::delete_by_id(artwork_id)
                .exec(&txn)
                .await
                .map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

async fn require_artwork<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    artwork_id: &str,
) -> Result<artworks::Model, HentaiError> {
    let row = artworks::Entity::find_by_id(artwork_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation(format!("Artwork 不存在: {artwork_id}")))?;
    if row.library_id != library_id {
        return Err(HentaiError::validation("Artwork 不属于该图集库".to_string()));
    }
    Ok(row)
}

async fn load_pages<C: ConnectionTrait>(
    db: &C,
    artwork_id: &str,
) -> Result<Vec<artwork_pages::Model>, HentaiError> {
    artwork_pages::Entity::find()
        .filter(artwork_pages::Column::ArtworkId.eq(artwork_id))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))
}

async fn delete_images_on_disk<C: ConnectionTrait>(
    db: &C,
    root_path: &str,
    library_id: &str,
    image_ids: &[String],
) -> Result<(), HentaiError> {
    if image_ids.is_empty() {
        return Ok(());
    }
    let rows = image_set_images::Entity::find()
        .filter(image_set_images::Column::LibraryId.eq(library_id))
        .filter(image_set_images::Column::ImageSetImageId.is_in(image_ids.to_vec()))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let by_id: HashMap<&str, &image_set_images::Model> = rows
        .iter()
        .map(|r| (r.image_set_image_id.as_str(), r))
        .collect();
    for id in image_ids {
        let Some(row) = by_id.get(id.as_str()) else {
            continue;
        };
        if row.carrier_kind != CarrierKind::Loose.as_str() || !row.member_path.is_empty() {
            return Err(HentaiError::validation(
                "仅支持删除散落图片；压缩包成员不支持磁盘变更".to_string(),
            ));
        }
        let path = resolve_under_root(root_path, &row.carrier_relative_path)?;
        if path.exists() {
            if std::fs::symlink_metadata(&path)
                .map(|m| m.file_type().is_symlink())
                .unwrap_or(false)
            {
                return Err(HentaiError::validation(format!(
                    "拒绝删除符号链接: {}",
                    row.carrier_relative_path
                )));
            }
            std::fs::remove_file(&path).map_err(|e| {
                HentaiError::validation(format!(
                    "删除图片失败: {}: {e}",
                    row.carrier_relative_path
                ))
            })?;
        }
    }
    image_set_images::Entity::delete_many()
        .filter(image_set_images::Column::ImageSetImageId.is_in(image_ids.to_vec()))
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}
