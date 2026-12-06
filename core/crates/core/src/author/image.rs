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
use crate::thumbnail::generate::{flatten_alpha_on_white, resize_to_max_long_edge};
use crate::thumbnail::hd::encode_hd_image;

use super::{ensure_author_exists, AuthorImageRef, AuthorImageSource};

/// Max accepted upload payload before decode (~16 MiB).
pub const AUTHOR_IMAGE_MAX_BYTES: usize = 16 * 1024 * 1024;

/// Avatar thumbnail long edge (catalog-style).
const AUTHOR_AVATAR_THUMB_MAX_EDGE: u32 = 512;
/// Background thumbnail long edge — wide banners need more than comic-cover 512.
const AUTHOR_BACKGROUND_THUMB_MAX_EDGE: u32 = 1280;
const AUTHOR_THUMB_JPEG_QUALITY: u8 = 90;
/// Stored background crop aspect (width / height); Pixiv-like 2:1 keeps vertical content.
const BACKGROUND_ASPECT_NUMERATOR: u64 = 2;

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

    /// Parses an author image slot name.
    ///
    /// # Errors
    ///
    /// Returns an error if the image slot is unsupported.
    pub fn parse(raw: &str) -> Result<Self, HentaiError> {
        match raw {
            "avatar" => Ok(Self::Avatar),
            "background" => Ok(Self::Background),
            other => Err(HentaiError::validation(format!(
                "未知作者图片槽位: {other}"
            ))),
        }
    }
}

/// Encode and persist a user-uploaded Author image for one slot.
/// # Errors
///
/// Returns an error if image data cannot be read, decoded, or stored.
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
/// # Errors
///
/// Returns an error if image data cannot be read, decoded, or stored.
pub async fn clear_author_image(author_id: i64, slot: AuthorImageSlot) -> Result<(), HentaiError> {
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
/// # Errors
///
/// Returns an error if image data cannot be read, decoded, or stored.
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
/// # Errors
///
/// Returns an error if image data cannot be read, decoded, or stored.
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
/// # Errors
///
/// Returns an error if image data cannot be read, decoded, or stored.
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
            "作者图片不能超过 {AUTHOR_IMAGE_MAX_BYTES} 字节"
        )));
    }
    let format = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|e| HentaiError::validation(e.to_string()))?
        .format();
    match format {
        Some(ImageFormat::Jpeg | ImageFormat::Png | ImageFormat::WebP) => {}
        _ => {
            return Err(HentaiError::validation("作者图片仅支持 JPEG、PNG 或 WebP"));
        }
    }
    let img = image::load_from_memory(bytes).map_err(|e| HentaiError::validation(e.to_string()))?;
    let cropped = crop_for_slot(&img, slot);
    let mut png = Vec::new();
    cropped
        .write_to(&mut Cursor::new(&mut png), ImageFormat::Png)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let hd = encode_hd_image(&png)?;
    let thumbnail = encode_author_thumbnail_jpeg(&png, slot)?;
    Ok(PreparedAuthorImage { thumbnail, hd })
}

fn encode_author_thumbnail_jpeg(
    source_bytes: &[u8],
    slot: AuthorImageSlot,
) -> Result<Vec<u8>, HentaiError> {
    let img = image::load_from_memory(source_bytes)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let flattened = flatten_alpha_on_white(&img);
    let max_edge = match slot {
        AuthorImageSlot::Avatar => AUTHOR_AVATAR_THUMB_MAX_EDGE,
        AuthorImageSlot::Background => AUTHOR_BACKGROUND_THUMB_MAX_EDGE,
    };
    let resized = resize_to_max_long_edge(&flattened, max_edge);
    let mut buf = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut buf, AUTHOR_THUMB_JPEG_QUALITY)
        .encode_image(&resized.to_rgb8())
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    Ok(buf)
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
            let target_width = u64::from(h) * BACKGROUND_ASPECT_NUMERATOR;
            if u64::from(w) == target_width {
                return img.clone();
            }
            if u64::from(w) > target_width {
                let new_w = h.saturating_mul(2).clamp(1, w);
                let x = (w - new_w) / 2;
                img.crop_imm(x, 0, new_w, h)
            } else {
                let new_h = (w / 2 + w % 2).clamp(1, h);
                // Top-biased: keep the top of the frame.
                img.crop_imm(0, 0, w, new_h)
            }
        }
    }
}

/// Rebuild thumbnail BLOBs from on-disk HD for every Author image row (quality upgrade).
///
/// Skips rows whose HD file is missing. Returns how many thumbnails were rewritten.
/// # Errors
///
/// Returns an error if image data cannot be read, decoded, or stored.
pub async fn regenerate_author_image_thumbnails() -> Result<u32, HentaiError> {
    with_library_write(|| async move {
        let db = connection()?;
        let rows = AuthorImageThumbnails::find()
            .all(&db)
            .await
            .map_err(|e| map_db_err(&e))?;
        let cache = ImageCache::app()?;
        let mut upgraded = 0u32;
        for row in rows {
            let Ok(slot) = AuthorImageSlot::parse(row.slot.as_str()) else {
                continue;
            };
            let Some(hd) = cache.read_author_image(&AuthorImageKey {
                author_id: row.author_id,
                slot: slot.as_str(),
            }) else {
                continue;
            };
            let Ok(thumbnail) = encode_author_thumbnail_jpeg(&hd, slot) else {
                continue;
            };
            let active = author_image_thumbnails::ActiveModel {
                author_id: Set(row.author_id),
                slot: Set(row.slot),
                thumbnail: Set(thumbnail),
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
            upgraded = upgraded.saturating_add(1);
        }
        if upgraded > 0 {
            crate::revision::notify_committed();
        }
        Ok(upgraded)
    })
    .await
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
    fn background_crop_is_two_to_one_top_biased() {
        let img = image::load_from_memory(&png_bytes(300, 300)).expect("load");
        let cropped = crop_for_slot(&img, AuthorImageSlot::Background);
        assert_eq!(cropped.dimensions(), (300, 150));
    }

    #[test]
    fn background_thumbnail_long_edge_is_larger_than_catalog_default() {
        let src = png_bytes(1600, 800);
        let prepared = prepare_author_image(&src, AuthorImageSlot::Background).expect("prepare");
        let thumb = image::load_from_memory(&prepared.thumbnail).expect("thumb");
        let (w, h) = thumb.dimensions();
        assert!(w.max(h) > 512, "got {w}x{h}");
        assert!(w.max(h) <= AUTHOR_BACKGROUND_THUMB_MAX_EDGE);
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
