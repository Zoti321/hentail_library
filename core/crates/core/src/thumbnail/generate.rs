use std::io::{BufReader, Read};
use std::path::Path;

use image::imageops::FilterType;
use image::{DynamicImage, GenericImageView, Rgba};
use sea_orm::{DatabaseConnection, EntityTrait, Set};
use zip::ZipArchive;

use crate::comic::ComicDto;
use crate::db::map_db_err;
use crate::entity::{comic_thumbnails, prelude::*};
use crate::error::HentaiError;
use crate::formats::read_rar_cover_bytes;
use crate::library::resolve_access_for_comic;
use crate::resource::{
    basename, basename_without_extension, can_generate_thumbnail, extension_lower,
    is_comic_image_extension, read_source_stat_with, ResourceAccess, ResourceKind,
};
use crate::util::natural_sort::compare_filename_natural;
use sea_orm::QuerySelect;

const MAX_LONG_EDGE: u32 = 512;
const JPEG_QUALITY: u8 = 85;

/// Performs the needs generation.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn thumbnail_needs_generation(
    db: &DatabaseConnection,
    comic: &ComicDto,
) -> Result<bool, HentaiError> {
    if !can_generate_thumbnail(&comic.resource_type) {
        return Ok(false);
    }
    let resolved = resolve_access_for_comic(comic)?;
    let Some((modified_ms, size)) =
        read_source_stat_with(resolved.as_dyn(), &comic.path, &comic.resource_type)?
    else {
        return Ok(false);
    };
    // Fingerprint / user-set check only — never load the thumbnail BLOB.
    let cached: Option<(bool, Option<i64>, Option<i64>)> =
        ComicThumbnails::find_by_id(comic.comic_id.clone())
            .select_only()
            .column(comic_thumbnails::Column::IsUserSet)
            .column(comic_thumbnails::Column::SourceModifiedMs)
            .column(comic_thumbnails::Column::SourceSize)
            .into_tuple()
            .one(db)
            .await
            .map_err(|e| map_db_err(&e))?;
    let Some((is_user_set, source_modified_ms, source_size)) = cached else {
        return Ok(true);
    };
    if is_user_set {
        return Ok(false);
    }
    Ok(source_modified_ms != Some(modified_ms) || source_size != Some(size))
}

/// Stores a generated catalog JPEG. On success returns the written bytes (command projection).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn store_thumbnail_for_comic(
    db: &DatabaseConnection,
    comic: &ComicDto,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let resolved = resolve_access_for_comic(comic)?;
    store_thumbnail_for_comic_with(db, resolved.as_dyn(), comic).await
}

/// Stores a generated catalog JPEG. On success returns the written bytes (command projection).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn store_thumbnail_for_comic_with(
    db: &DatabaseConnection,
    access: &dyn ResourceAccess,
    comic: &ComicDto,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let Some((modified_ms, size)) =
        read_source_stat_with(access, &comic.path, &comic.resource_type)?
    else {
        return Ok(None);
    };
    let path = comic.path.clone();
    let resource_type = comic.resource_type.clone();
    // Remote access cannot cross await/spawn_blocking — generate on this thread when Remote,
    // or use local path helper when Local (resolved already used above for stat).
    let jpeg = generate_thumbnail_jpeg_with(access, &path, &resource_type)?;
    let Some(jpeg) = jpeg else {
        return Ok(None);
    };
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| crate::util::milliseconds_to_i64(d.as_millis()));
    let active = comic_thumbnails::ActiveModel {
        comic_id: Set(comic.comic_id.clone()),
        thumbnail: Set(jpeg.clone()),
        updated_at: Set(now),
        source_modified_ms: Set(Some(modified_ms)),
        source_size: Set(Some(size)),
        is_user_set: Set(false),
        source_page_index: Set(None),
    };
    ComicThumbnails::insert(active)
        .on_conflict(
            sea_orm::sea_query::OnConflict::column(comic_thumbnails::Column::ComicId)
                .update_columns([
                    comic_thumbnails::Column::Thumbnail,
                    comic_thumbnails::Column::UpdatedAt,
                    comic_thumbnails::Column::SourceModifiedMs,
                    comic_thumbnails::Column::SourceSize,
                    comic_thumbnails::Column::SourcePageIndex,
                ])
                .to_owned(),
        )
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(Some(jpeg))
}

/// Generates the thumbnail JPEG.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub fn generate_thumbnail_jpeg(
    path: &Path,
    resource_type: &str,
) -> Result<Option<Vec<u8>>, HentaiError> {
    generate_thumbnail_jpeg_with(
        crate::resource::local_access(),
        &path.to_string_lossy(),
        resource_type,
    )
}

/// Generates the thumbnail JPEG with.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub fn generate_thumbnail_jpeg_with(
    access: &dyn ResourceAccess,
    location: &str,
    resource_type: &str,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let source = load_cover_bytes(access, location, resource_type)?;
    let Some(bytes) = source else {
        return Ok(None);
    };
    encode_thumbnail_jpeg(&bytes)
}

/// Encodes the thumbnail JPEG.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub fn encode_thumbnail_jpeg(source_bytes: &[u8]) -> Result<Option<Vec<u8>>, HentaiError> {
    let img = image::load_from_memory(source_bytes)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let flattened = flatten_alpha_on_white(&img);
    let resized = resize_to_max_long_edge(&flattened, MAX_LONG_EDGE);
    let mut buf = Vec::new();
    let mut encoder = image::codecs::jpeg::JpegEncoder::new_with_quality(&mut buf, JPEG_QUALITY);
    encoder
        .encode_image(&resized)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    Ok(Some(buf))
}

pub(crate) fn flatten_alpha_on_white(img: &DynamicImage) -> DynamicImage {
    if !img.color().has_alpha() {
        return img.clone();
    }
    let rgba = img.to_rgba8();
    let (w, h) = rgba.dimensions();
    let mut canvas = image::RgbaImage::from_pixel(w, h, Rgba([255, 255, 255, 255]));
    image::imageops::overlay(&mut canvas, &rgba, 0, 0);
    DynamicImage::ImageRgba8(canvas)
}

pub(crate) fn resize_to_max_long_edge(img: &DynamicImage, max_long_edge: u32) -> DynamicImage {
    let (w, h) = img.dimensions();
    let long_edge = w.max(h);
    if long_edge <= max_long_edge {
        return img.clone();
    }
    if w >= h {
        img.resize(max_long_edge, (h * max_long_edge) / w, FilterType::Lanczos3)
    } else {
        img.resize((w * max_long_edge) / h, max_long_edge, FilterType::Lanczos3)
    }
}

pub(super) fn load_cover_bytes(
    access: &dyn ResourceAccess,
    location: &str,
    resource_type: &str,
) -> Result<Option<Vec<u8>>, HentaiError> {
    match resource_type {
        "dir" => load_dir_cover(access, location),
        "zip" | "cbz" => load_zip_cover(access, location),
        "rar" | "cbr" => {
            if location.starts_with("http://") || location.starts_with("https://") {
                // Materialize remotely for path-bound cover extract.
                let mut stream = access.open_stream(location)?;
                let mut temp = tempfile::NamedTempFile::new()
                    .map_err(|e| HentaiError::validation(e.to_string()))?;
                std::io::copy(&mut stream, &mut temp)
                    .map_err(|e| HentaiError::remote_unreachable(e.to_string()))?;
                read_rar_cover_bytes(temp.path())
            } else {
                read_rar_cover_bytes(Path::new(location))
            }
        }
        "epub" => load_epub_cover(access, location),
        _ => Ok(None),
    }
}

fn load_dir_cover(access: &dyn ResourceAccess, dir: &str) -> Result<Option<Vec<u8>>, HentaiError> {
    let mut image_files = Vec::new();
    for entry in access.list(dir)? {
        if entry.kind == ResourceKind::File
            && is_comic_image_extension(&extension_lower(Path::new(&entry.name)))
        {
            image_files.push(entry);
        }
    }
    if image_files.is_empty() {
        return Ok(None);
    }
    image_files.sort_by(|a, b| compare_filename_natural(&a.name, &b.name));
    let mut chosen = &image_files[0];
    for f in &image_files {
        if basename_without_extension(Path::new(&f.name)).eq_ignore_ascii_case("cover") {
            chosen = f;
            break;
        }
    }
    let mut stream = access.open_stream(&chosen.location)?;
    let mut buf = Vec::new();
    stream
        .read_to_end(&mut buf)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    Ok(Some(buf))
}

fn load_zip_cover(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let stream = access.open_stream(location)?;
    let mut archive = ZipArchive::new(BufReader::new(stream))
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let mut entries: Vec<(String, usize)> = Vec::new();
    for i in 0..archive.len() {
        let entry = archive
            .by_index(i)
            .map_err(|e| HentaiError::validation(e.to_string()))?;
        let name = entry.name().replace('\\', "/");
        if entry.is_dir() || name.ends_with('/') {
            continue;
        }
        let ext = Path::new(&name)
            .extension()
            .and_then(|e| e.to_str())
            .map_or_default(|e| format!(".{}", e.to_lowercase()));
        if is_comic_image_extension(&ext) {
            entries.push((name, i));
        }
    }
    if entries.is_empty() {
        return Ok(None);
    }
    entries.sort_by(|a, b| {
        compare_filename_natural(&basename(Path::new(&a.0)), &basename(Path::new(&b.0)))
    });
    let mut chosen_idx = entries[0].1;
    for (name, idx) in &entries {
        if basename_without_extension(Path::new(name)).eq_ignore_ascii_case("cover") {
            chosen_idx = *idx;
            break;
        }
    }
    let mut file = archive
        .by_index(chosen_idx)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let mut buf = Vec::new();
    file.read_to_end(&mut buf)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    Ok(Some(buf))
}

fn load_epub_cover(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<Vec<u8>>, HentaiError> {
    let stream = access.open_stream(location)?;
    let mut archive = ZipArchive::new(BufReader::new(stream))
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let mut images: Vec<(String, usize)> = Vec::new();
    for i in 0..archive.len() {
        let entry = archive
            .by_index(i)
            .map_err(|e| HentaiError::validation(e.to_string()))?;
        let name = entry.name().replace('\\', "/");
        if entry.is_dir() || name.ends_with('/') {
            continue;
        }
        let ext = Path::new(&name)
            .extension()
            .and_then(|e| e.to_str())
            .map_or_default(|e| format!(".{}", e.to_lowercase()));
        if is_comic_image_extension(&ext) {
            images.push((name, i));
        }
    }
    if images.is_empty() {
        return Ok(None);
    }
    let mut chosen_idx = images[0].1;
    for (name, idx) in &images {
        if basename(Path::new(name)).to_lowercase().contains("cover") {
            chosen_idx = *idx;
            break;
        }
    }
    let mut file = archive
        .by_index(chosen_idx)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let mut buf = Vec::new();
    file.read_to_end(&mut buf)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    Ok(Some(buf))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::resource::FakeResourceAccess;
    use std::io::{Cursor, Write};
    use zip::write::SimpleFileOptions;
    use zip::ZipWriter;

    #[test]
    fn fake_access_loads_zip_cover_bytes_without_disk() {
        let mut bytes = Vec::new();
        {
            let mut zip = ZipWriter::new(Cursor::new(&mut bytes));
            zip.start_file("cover.jpg", SimpleFileOptions::default())
                .expect("start");
            zip.write_all(b"fake-cover-jpeg").expect("write");
            zip.finish().expect("finish");
        }
        let mut fake = FakeResourceAccess::new();
        fake.insert_file("/lib/comic.cbz", bytes);

        let cover = load_cover_bytes(&fake, "/lib/comic.cbz", "cbz")
            .expect("load")
            .expect("cover bytes");
        assert_eq!(cover, b"fake-cover-jpeg");
    }
}
