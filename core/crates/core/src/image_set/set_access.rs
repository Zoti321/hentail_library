use sea_orm::{ColumnTrait, ConnectionTrait, EntityTrait, QueryFilter};

use crate::db::map_db_err;
use crate::entity::{image_set_images, image_sets};
use crate::error::HentaiError;

/// Loads the Image set and asserts it belongs to `library_id`.
pub(crate) async fn require_set<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    image_set_id: &str,
) -> Result<image_sets::Model, HentaiError> {
    let set = image_sets::Entity::find_by_id(image_set_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation(format!("图集不存在: {image_set_id}")))?;
    if set.library_id != library_id {
        return Err(HentaiError::validation("图集不属于该图集库".to_string()));
    }
    Ok(set)
}

pub(crate) async fn load_set_images<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    image_set_id: &str,
) -> Result<Vec<image_set_images::Model>, HentaiError> {
    image_set_images::Entity::find()
        .filter(image_set_images::Column::LibraryId.eq(library_id))
        .filter(image_set_images::Column::ImageSetId.eq(image_set_id))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))
}
