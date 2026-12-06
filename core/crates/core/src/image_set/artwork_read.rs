//! Read-session page construction helpers (ADR-0079 / #681).
//!
//! Whole-set flatten = Artwork order × in-Artwork page order, skipping trashed Artworks/pages.
//! Single-Artwork construction returns that Artwork's non-trashed pages only.

use sea_orm::{DatabaseBackend, EntityTrait, Statement};

use crate::db::{connection, map_db_err};
use crate::entity::image_set_images;
use crate::error::HentaiError;

use super::artwork::{require_artwork, text_value};
use super::catalog::image_set_image_from_row;
use super::dto::ImageSetImageDto;
use super::set_access::require_set;

/// Non-trashed pages of one Artwork in page order.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn build_artwork_read_pages(
    library_id: &str,
    artwork_id: &str,
) -> Result<Vec<ImageSetImageDto>, HentaiError> {
    let db = connection()?;
    let artwork = require_artwork(&db, library_id, artwork_id).await?;
    if artwork.trashed {
        return Err(HentaiError::validation(format!(
            "Artwork 已回收，无法阅读：{artwork_id}"
        )));
    }
    require_set(&db, library_id, &artwork.image_set_id).await?;
    load_visible_images(&db, "a.artwork_id = ?", vec![text_value(artwork_id)]).await
}

/// Whole-set flatten: Artwork `sort_order` × page `sort_order`, skipping trash.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn build_image_set_read_pages(
    library_id: &str,
    image_set_id: &str,
) -> Result<Vec<ImageSetImageDto>, HentaiError> {
    let db = connection()?;
    require_set(&db, library_id, image_set_id).await?;
    load_visible_images(
        &db,
        "a.library_id = ? AND a.image_set_id = ?",
        vec![text_value(library_id), text_value(image_set_id)],
    )
    .await
}

/// One query: visible pages of the scoped Artworks, in Artwork × page order. Artworks whose pages
/// are all page-trashed contribute nothing, so they are hidden without an Artwork-trash.
async fn load_visible_images<C: sea_orm::ConnectionTrait>(
    db: &C,
    scope_sql: &str,
    values: Vec<sea_orm::Value>,
) -> Result<Vec<ImageSetImageDto>, HentaiError> {
    let sql = format!(
        "SELECT i.* FROM artwork_pages p \
         JOIN artworks a ON a.artwork_id = p.artwork_id \
         JOIN image_set_images i ON i.image_set_image_id = p.image_set_image_id \
         WHERE a.trashed = 0 AND p.trashed = 0 AND {scope_sql} \
         ORDER BY a.sort_order, a.artwork_id, p.sort_order, p.image_set_image_id"
    );
    let rows = image_set_images::Entity::find()
        .from_raw_sql(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(rows.into_iter().map(image_set_image_from_row).collect())
}
