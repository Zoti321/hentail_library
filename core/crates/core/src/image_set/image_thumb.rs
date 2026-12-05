//! Per–Image set image preview JPEG ≤512 for detail grids (ADR-0080).

mod queue;

use std::collections::HashMap;
use std::hash::BuildHasher;
use std::path::{Component, Path, PathBuf};

use sea_orm::{EntityTrait, QuerySelect, Set};

use crate::db::{connection, map_db_err};
use crate::entity::{image_set_image_thumbnails, prelude::*};
use crate::error::HentaiError;
use crate::library::find_library_by_id;
use crate::reader::load_image_set_page_bytes;
use crate::resource::{local_access, read_source_stat_with};
use crate::thumbnail::encode_thumbnail_jpeg;

use super::catalog::{image_set_image_from_row, list_image_set_images, list_image_sets};
use super::dto::ImageSetImageDto;

pub use queue::{
    enqueue_image_set_image_thumbs_low, ensure_image_set_image_thumb,
    watch_image_set_image_thumb_events, ImageSetImageThumbEvent,
};

#[derive(Debug, Clone)]
pub struct ImageSetImageThumbDto {
    pub image_set_image_id: String,
    pub thumbnail: Vec<u8>,
    pub source_modified_ms: i64,
    pub source_size: i64,
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| crate::util::milliseconds_to_i64(d.as_millis()))
}

/// Finds the image set image thumb.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_image_set_image_thumb(
    image_set_image_id: &str,
) -> Result<Option<ImageSetImageThumbDto>, HentaiError> {
    let db = connection()?;
    let row = ImageSetImageThumbnails::find_by_id(image_set_image_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(|r| ImageSetImageThumbDto {
        image_set_image_id: r.image_set_image_id,
        thumbnail: r.thumbnail,
        source_modified_ms: r.source_modified_ms,
        source_size: r.source_size,
    }))
}

/// Fingerprint check only — never load the thumbnail BLOB.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn image_set_image_thumb_needs_generation(
    library_id: &str,
    image: &ImageSetImageDto,
) -> Result<bool, HentaiError> {
    let Some((modified_ms, size)) = carrier_fingerprint(library_id, image).await? else {
        return Ok(false);
    };
    let db = connection()?;
    let cached: Option<(i64, i64)> = ImageSetImageThumbnails::find_by_id(&image.image_set_image_id)
        .select_only()
        .column(image_set_image_thumbnails::Column::SourceModifiedMs)
        .column(image_set_image_thumbnails::Column::SourceSize)
        .into_tuple()
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let Some((cached_ms, cached_size)) = cached else {
        return Ok(true);
    };
    Ok(cached_ms != modified_ms || cached_size != size)
}

/// Stores preview JPEG. On success returns written bytes.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn store_image_set_image_thumb(
    library_id: &str,
    image: &ImageSetImageDto,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let Some((modified_ms, size)) = carrier_fingerprint(library_id, image).await? else {
        return Ok(None);
    };
    let source = load_image_set_page_bytes(library_id, image).await?;
    let jpeg = encode_thumbnail_jpeg(&source)?
        .ok_or_else(|| HentaiError::validation("无法生成图集图片预览缩略图".to_string()))?;
    let db = connection()?;
    let active = image_set_image_thumbnails::ActiveModel {
        image_set_image_id: Set(image.image_set_image_id.clone()),
        thumbnail: Set(jpeg.clone()),
        source_modified_ms: Set(modified_ms),
        source_size: Set(size),
        updated_at: Set(now_ms()),
    };
    ImageSetImageThumbnails::insert(active)
        .on_conflict(
            sea_orm::sea_query::OnConflict::column(
                image_set_image_thumbnails::Column::ImageSetImageId,
            )
            .update_columns([
                image_set_image_thumbnails::Column::Thumbnail,
                image_set_image_thumbnails::Column::SourceModifiedMs,
                image_set_image_thumbnails::Column::SourceSize,
                image_set_image_thumbnails::Column::UpdatedAt,
            ])
            .to_owned(),
        )
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(Some(jpeg))
}

pub async fn find_image_set_image_by_id(
    image_set_image_id: &str,
) -> Result<Option<ImageSetImageDto>, HentaiError> {
    let db = connection()?;
    let row = ImageSetImages::find_by_id(image_set_image_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(image_set_image_from_row))
}

/// Image ids in a library whose preview thumb is missing or stale (projection only).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_image_set_image_thumb_targets(
    library_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let sets = list_image_sets(library_id).await?;
    let mut out = Vec::new();
    for set in sets {
        let images = list_image_set_images(library_id, &set.image_set_id).await?;
        for image in images {
            if image_set_image_thumb_needs_generation(library_id, &image).await? {
                out.push(image.image_set_image_id);
            }
        }
    }
    Ok(out)
}

async fn carrier_fingerprint(
    library_id: &str,
    image: &ImageSetImageDto,
) -> Result<Option<(i64, i64)>, HentaiError> {
    let library = find_library_by_id(library_id)
        .await?
        .ok_or_else(|| HentaiError::validation(format!("图集库不存在: {library_id}")))?;
    let carrier = resolve_carrier_path(&library.root_path, &image.carrier_relative_path)?;
    let resource_type = carrier_resource_type(&image.carrier_kind);
    read_source_stat_with(local_access(), &carrier.to_string_lossy(), resource_type)
}

fn carrier_resource_type(carrier_kind: &str) -> &'static str {
    match carrier_kind {
        "zip" => "zip",
        "rar" => "rar",
        "sevenz" => "7z",
        _ => "jpg",
    }
}

fn resolve_carrier_path(root: &str, carrier_relative_path: &str) -> Result<PathBuf, HentaiError> {
    let relative = Path::new(carrier_relative_path);
    let safe = !carrier_relative_path.is_empty()
        && relative
            .components()
            .all(|component| matches!(component, Component::Normal(_)));
    if !safe {
        return Err(HentaiError::validation(format!(
            "图集载体路径无效: {carrier_relative_path}"
        )));
    }
    Ok(Path::new(root).join(relative))
}

/// Re-insert preview thumbs under new image ids during Path migration (before old images delete).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn rekey_image_set_image_thumbs<C: sea_orm::ConnectionTrait, S: BuildHasher>(
    db: &C,
    image_id_map: &HashMap<String, String, S>,
) -> Result<(), HentaiError> {
    for (from_id, to_id) in image_id_map {
        if from_id == to_id {
            continue;
        }
        let Some(row) = ImageSetImageThumbnails::find_by_id(from_id.clone())
            .one(db)
            .await
            .map_err(|e| map_db_err(&e))?
        else {
            continue;
        };
        let active = image_set_image_thumbnails::ActiveModel {
            image_set_image_id: Set(to_id.clone()),
            thumbnail: Set(row.thumbnail),
            source_modified_ms: Set(row.source_modified_ms),
            source_size: Set(row.source_size),
            updated_at: Set(row.updated_at),
        };
        ImageSetImageThumbnails::insert(active)
            .exec(db)
            .await
            .map_err(|e| map_db_err(&e))?;
        // Old row cascades when the old image row is deleted.
    }
    Ok(())
}

#[allow(dead_code)]
/// Invalidates the image set image thumb.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn invalidate_image_set_image_thumb(image_set_image_id: &str) -> Result<(), HentaiError> {
    let db = connection()?;
    ImageSetImageThumbnails::delete_by_id(image_set_image_id)
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}
