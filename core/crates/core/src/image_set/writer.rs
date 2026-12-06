use sea_orm::sea_query::Expr;
use sea_orm::{ColumnTrait, DatabaseTransaction, EntityTrait, QueryFilter};

use crate::db::map_db_err;
use crate::entity::{image_set_images, image_sets, unclassified_resources};
use crate::error::HentaiError;

use crate::path_migration::apply_image_set_rekeys;

use super::artwork_facets::prune_empty_artworks;
use super::plan::ImageSetPlan;

const CHUNK: usize = 400;

/// Applies the plan in dependency order: children are removed before parents, and parents are inserted before children.
pub(crate) async fn apply_image_set_plan(
    txn: &DatabaseTransaction,
    library_id: &str,
    plan: &ImageSetPlan,
) -> Result<(), HentaiError> {
    apply_image_set_rekeys(txn, &plan.migrations).await?;
    for chunk in plan.images_delete.chunks(CHUNK) {
        image_set_images::Entity::delete_many()
            .filter(image_set_images::Column::ImageSetImageId.is_in(chunk.to_vec()))
            .exec(txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    if !plan.images_delete.is_empty() {
        prune_empty_artworks(txn).await?;
    }
    for chunk in plan.unclassified_delete.chunks(CHUNK) {
        unclassified_resources::Entity::delete_many()
            .filter(unclassified_resources::Column::LibraryId.eq(library_id))
            .filter(unclassified_resources::Column::RelativePath.is_in(chunk.to_vec()))
            .exec(txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    for chunk in plan.sets_delete.chunks(CHUNK) {
        image_sets::Entity::delete_many()
            .filter(image_sets::Column::ImageSetId.is_in(chunk.to_vec()))
            .exec(txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    for (id, name) in &plan.sets_update {
        // A user write committed after planning wins over the stale scan merge.
        image_sets::Entity::update_many()
            .col_expr(image_sets::Column::Name, Expr::value(name.clone()))
            .filter(image_sets::Column::ImageSetId.eq(id.as_str()))
            .filter(image_sets::Column::NameLocked.eq(false))
            .exec(txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    for chunk in plan.sets_insert.chunks(CHUNK) {
        image_sets::Entity::insert_many(chunk.iter().cloned().map(image_sets::ActiveModel::from))
            .exec(txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    for chunk in plan.images_insert.chunks(CHUNK) {
        image_set_images::Entity::insert_many(
            chunk
                .iter()
                .cloned()
                .map(image_set_images::ActiveModel::from),
        )
        .exec(txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    // Upsert Unclassified: delete-then-insert for changed rows (paths already in delete list).
    for chunk in plan.unclassified_insert.chunks(CHUNK) {
        unclassified_resources::Entity::insert_many(
            chunk
                .iter()
                .cloned()
                .map(unclassified_resources::ActiveModel::from),
        )
        .exec(txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}
