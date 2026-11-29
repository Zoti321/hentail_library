//! Read-session page construction helpers (ADR-0079 / #681).
//!
//! Whole-set flatten = Artwork order × in-Artwork page order, skipping trashed Artworks/pages.
//! Single-Artwork construction returns that Artwork's non-trashed pages only.

use sea_orm::{ColumnTrait, EntityTrait, QueryFilter, QueryOrder};

use crate::db::{connection, map_db_err};
use crate::entity::{artwork_pages, artworks, image_set_images};
use crate::error::HentaiError;

use super::catalog::image_set_image_from_row;
use super::dto::ImageSetImageDto;
use super::workspace::require_set;

/// Non-trashed pages of one Artwork in page order.
pub async fn build_artwork_read_pages(
    library_id: &str,
    artwork_id: &str,
) -> Result<Vec<ImageSetImageDto>, HentaiError> {
    let db = connection()?;
    let artwork = artworks::Entity::find_by_id(artwork_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation(format!("Artwork 不存在: {artwork_id}")))?;
    if artwork.library_id != library_id {
        return Err(HentaiError::validation("Artwork 不属于该图集库".to_string()));
    }
    if artwork.trashed {
        return Err(HentaiError::validation(format!(
            "Artwork 已回收，无法阅读：{artwork_id}"
        )));
    }
    require_set(&db, library_id, &artwork.image_set_id).await?;
    load_visible_pages(&db, artwork_id).await
}

/// Whole-set flatten: Artwork `sort_order` × page `sort_order`, skipping trash.
pub async fn build_image_set_read_pages(
    library_id: &str,
    image_set_id: &str,
) -> Result<Vec<ImageSetImageDto>, HentaiError> {
    let db = connection()?;
    require_set(&db, library_id, image_set_id).await?;
    let artworks = artworks::Entity::find()
        .filter(artworks::Column::LibraryId.eq(library_id))
        .filter(artworks::Column::ImageSetId.eq(image_set_id))
        .filter(artworks::Column::Trashed.eq(false))
        .order_by_asc(artworks::Column::SortOrder)
        .order_by_asc(artworks::Column::ArtworkId)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut pages = Vec::new();
    for artwork in artworks {
        let mut visible = load_visible_pages(&db, &artwork.artwork_id).await?;
        // Hide Artworks whose every page is page-trashed (no auto Artwork-trash).
        if visible.is_empty() {
            continue;
        }
        pages.append(&mut visible);
    }
    Ok(pages)
}

async fn load_visible_pages(
    db: &sea_orm::DatabaseConnection,
    artwork_id: &str,
) -> Result<Vec<ImageSetImageDto>, HentaiError> {
    let page_rows = artwork_pages::Entity::find()
        .filter(artwork_pages::Column::ArtworkId.eq(artwork_id))
        .filter(artwork_pages::Column::Trashed.eq(false))
        .order_by_asc(artwork_pages::Column::SortOrder)
        .order_by_asc(artwork_pages::Column::ImageSetImageId)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut out = Vec::with_capacity(page_rows.len());
    for page in page_rows {
        let Some(image) = image_set_images::Entity::find_by_id(&page.image_set_image_id)
            .one(db)
            .await
            .map_err(|e| map_db_err(&e))?
        else {
            continue;
        };
        out.push(image_set_image_from_row(image));
    }
    Ok(out)
}
