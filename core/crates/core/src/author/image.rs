//! User-uploaded Author image: encode, persist thumbnail BLOB + HD file, resolve/load/clear.

use std::io::Cursor;

use image::{DynamicImage, GenericImageView, ImageFormat, ImageReader};
use sea_orm::{ColumnTrait, EntityTrait, QueryFilter, Set};

use crate::comic::now_ms;
use crate::db::{connection, map_db_err};
use crate::entity::{author_image_thumbnails, prelude::*};
use crate::error::HentaiError;
use crate::image_cache::{AuthorImageKey, ImageCache};
use crate::library_write::with_library_write;
use crate::thumbnail::hd::encode_hd_image;
use crate::thumbnail::encode_thumbnail_jpeg;

use super::{ensure_author_exists, AuthorImageRef, AuthorImageSource};

/// Max accepted upload payload before decode (~16 MiB).
pub const AUTHOR_IMAGE_MAX_BYTES: usize = 16 * 1024 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthorImageSlot {
    Avatar,
    Background,
}

impl AuthorImageSlot {
    #[must_use]
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Avatar => "avatar",
            Self::Background => "background",
        }
    }
}

/// Encode and persist a user-uploaded Author image for one slot.
pub async fn set_author_image(
    author_id: i64,
    slot: AuthorImageSlot,
    bytes: Vec<u8>,
) -> Result<(), HentaiError> {
    with_library_write(|| async move {
        let prepared = prepare_author_image(&bytes, slot)?;
        let db = connection()?;
        ensure_author_exists(&db, author_id).await?;
        let cache = ImageCache::app()?;
        let key = AuthorImageKey {
            author_id,
            slot: slot.as_str(),
        };
        cache.write_author_image(&key, &prepared.hd)?;
        let active = author_image_thumbnails::ActiveModel {
            author_id: Set(author_id),
            slot: Set(slot.as_str().to_string()),
            thumbnail: Set(prepared.thumbnail),
            updated_at: Set(now_ms()),
        };
        AuthorImageThumbnails::insert(active)
            .on_conflict(
                sea_orm::sea_query::OnConflict::columns([
                    author_image_thumbnails::Column::AuthorId,
                    author_image_thumbnails::Column::Slot,
                ])
                .update_columns([
                    author_image_thumbnails::Column::Thumbnail,
                    author_image_thumbnails::Column::UpdatedAt,
                ])
                .to_owned(),
            )
            .exec(&db)
            .await
            .map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Clear one Author image slot (thumbnail row + HD file).
pub async fn clear_author_image(
    author_id: i64,
    slot: AuthorImageSlot,
) -> Result<(), HentaiError> {
    with_library_write(|| async move {
        let db = connection()?;
        ensure_author_exists(&db, author_id).await?;
        AuthorImageThumbnails::delete_many()
            .filter(author_image_thumbnails::Column::AuthorId.eq(author_id))
            .filter(author_image_thumbnails::Column::Slot.eq(slot.as_str()))
            .exec(&db)
            .await
            .map_err(|e| map_db_err(&e))?;
        if let Ok(cache) = ImageCache::app() {
            let _ = cache.invalidate_author_image(author_id, slot.as_str());
        }
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Resolve which slots have a user-uploaded Author image.
pub async fn resolve_author_image(author_id: i64) -> Result<AuthorImageRef, HentaiError> {
    let db = connection()?;
    let rows = AuthorImageThumbnails::find()
        .filter(author_image_thumbnails::Column::AuthorId.eq(author_id))
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut avatar = AuthorImageSource::None;
    let mut background = AuthorImageSource::None;
    for row in rows {
        match row.slot.as_str() {
            "avatar" => avatar = AuthorImageSource::UserUploaded,
            "background" => background = AuthorImageSource::UserUploaded,
            _ => {}
        }
    }
    Ok(AuthorImageRef {
        avatar_source: avatar,
        background_source: background,
    })
}

/// Load HD bytes for one slot; `None` when unset or HD file missing.
pub fn load_author_image(
    author_id: i64,
    slot: AuthorImageSlot,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let cache = ImageCache::app()?;
    Ok(cache.read_author_image(&AuthorImageKey {
        author_id,
        slot: slot.as_str(),
    }))
}

/// Load thumbnail BLOB for one slot; `None` when unset.
pub async fn load_author_image_thumbnail(
    author_id: i64,
    slot: AuthorImageSlot,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let db = connection()?;
    let row = AuthorImageThumbnails::find()
        .filter(author_image_thumbnails::Column::AuthorId.eq(author_id))
        .filter(author_image_thumbnails::Column::Slot.eq(slot.as_str()))
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(|r| r.thumbnail))
}

#[derive(Debug)]
struct PreparedAuthorImage {
    thumbnail: Vec<u8>,
    hd: Vec<u8>,
}

fn prepare_author_image(
    bytes: &[u8],
    slot: AuthorImageSlot,
) -> Result<PreparedAuthorImage, HentaiError> {
    if bytes.len() > AUTHOR_IMAGE_MAX_BYTES {
        return Err(HentaiError::validation(format!(
            "作者图片不能超过 {} 字节",
            AUTHOR_IMAGE_MAX_BYTES
        )));
    }
    let format = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|e| HentaiError::validation(e.to_string()))?
        .format();
    match format {
        Some(ImageFormat::Jpeg | ImageFormat::Png | ImageFormat::WebP) => {}
        _ => {
            return Err(HentaiError::validation(
                "作者图片仅支持 JPEG、PNG 或 WebP",
            ));
        }
    }
    let img = image::load_from_memory(bytes)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let cropped = crop_for_slot(&img, slot);
    let mut png = Vec::new();
    cropped
        .write_to(&mut Cursor::new(&mut png), ImageFormat::Png)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let hd = encode_hd_image(&png)?;
    let thumbnail = encode_thumbnail_jpeg(&png)?
        .ok_or_else(|| HentaiError::validation("无法生成作者图片缩略图"))?;
    Ok(PreparedAuthorImage { thumbnail, hd })
}

fn crop_for_slot(img: &DynamicImage, slot: AuthorImageSlot) -> DynamicImage {
    let (w, h) = img.dimensions();
    if w == 0 || h == 0 {
        return img.clone();
    }
    match slot {
        AuthorImageSlot::Avatar => {
            let side = w.min(h);
            let x = (w - side) / 2;
            let y = (h - side) / 2;
            img.crop_imm(x, y, side, side)
        }
        AuthorImageSlot::Background => {
            const TARGET: f64 = 3.0;
            let current = f64::from(w) / f64::from(h);
            if (current - TARGET).abs() < f64::EPSILON {
                return img.clone();
            }
            if current > TARGET {
                let new_w = ((f64::from(h) * TARGET).round() as u32).clamp(1, w);
                let x = (w - new_w) / 2;
                img.crop_imm(x, 0, new_w, h)
            } else {
                let new_h = ((f64::from(w) / TARGET).round() as u32).clamp(1, h);
                // Top-biased: keep the top of the frame.
                img.crop_imm(0, 0, w, new_h)
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::{ImageBuffer, Rgb};

    fn png_bytes(width: u32, height: u32) -> Vec<u8> {
        let img: ImageBuffer<Rgb<u8>, Vec<u8>> =
            ImageBuffer::from_pixel(width, height, Rgb([10, 20, 30]));
        let mut out = Vec::new();
        img.write_to(&mut Cursor::new(&mut out), ImageFormat::Png)
            .expect("png");
        out
    }

    #[test]
    fn avatar_crop_is_square_center() {
        let img = image::load_from_memory(&png_bytes(300, 100)).expect("load");
        let cropped = crop_for_slot(&img, AuthorImageSlot::Avatar);
        assert_eq!(cropped.dimensions(), (100, 100));
    }

    #[test]
    fn background_crop_is_three_to_one_top_biased() {
        let img = image::load_from_memory(&png_bytes(300, 300)).expect("load");
        let cropped = crop_for_slot(&img, AuthorImageSlot::Background);
        assert_eq!(cropped.dimensions(), (300, 100));
    }

    #[test]
    fn oversized_upload_is_rejected() {
        let bytes = vec![0u8; AUTHOR_IMAGE_MAX_BYTES + 1];
        let err = prepare_author_image(&bytes, AuthorImageSlot::Avatar).expect_err("size");
        assert!(err.to_string().contains("不能超过"));
    }

    #[test]
    fn non_image_bytes_are_rejected() {
        let err = prepare_author_image(b"not-an-image", AuthorImageSlot::Avatar).expect_err("fmt");
        assert!(!err.to_string().is_empty());
    }
}
