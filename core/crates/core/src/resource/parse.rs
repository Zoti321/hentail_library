use std::io::{BufReader, Read};
use std::path::{Path, PathBuf};
use std::time::{Duration, UNIX_EPOCH};

use zip::ZipArchive;

use crate::comic::now_ms;
use crate::comic_id::comic_id_from_path;
use crate::error::HentaiError;
use crate::formats::{
    count_pdf_pages, count_rar_images, count_sevenz_images, read_pdf_embedded_meta,
};

use super::access::{local_access, ResourceAccess, ResourceKind};
use super::epub::collect_epub_spine_image_names;
use super::media::{
    basename, basename_without_extension, extension_lower, is_comic_image_extension,
};
use super::stat::read_resource_size_with;

/// Disk Resource after parse — not a Comic; Library sync maps via [`parsed_to_comic`].
#[derive(Debug, Clone)]
pub struct ParsedResource {
    pub path: String,
    pub resource_type: String,
    pub title: String,
    pub authors: Vec<String>,
    pub page_count: i32,
    pub description: Option<String>,
    pub published_at: Option<i64>,
    pub resource_size: i64,
    pub metadata: Option<crate::resource_metadata::MetadataSnapshot>,
}

#[must_use]
pub fn comic_id_for_path(path: &str) -> String {
    comic_id_from_path(path)
}

#[allow(clippy::too_many_arguments)]
fn finalize_parsed_with(
    access: &dyn ResourceAccess,
    location: &str,
    resource_type: &str,
    title: String,
    authors: Vec<String>,
    page_count: i32,
    description: Option<String>,
    published_at: Option<i64>,
) -> Result<Option<ParsedResource>, HentaiError> {
    if page_count <= 0 {
        return Ok(None);
    }
    let Some(resource_size) = read_resource_size_with(access, location, resource_type)? else {
        return Ok(None);
    };
    Ok(Some(ParsedResource {
        path: location.to_string(),
        resource_type: resource_type.to_string(),
        title,
        authors,
        page_count,
        description,
        published_at,
        resource_size,
        metadata: None,
    }))
}

/// Parses the directory.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_directory(dir: &Path) -> Result<Option<ParsedResource>, HentaiError> {
    parse_directory_with(local_access(), &dir.to_string_lossy())
}

/// Parses the directory with.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_directory_with(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    let Some(stat) = access.stat(location)? else {
        return Ok(None);
    };
    if stat.kind != ResourceKind::Dir {
        return Ok(None);
    }
    let mut files = Vec::new();
    let mut metadata = None;
    for entry in access.list(location)? {
        if entry.kind == ResourceKind::Dir {
            return Ok(None);
        }
        if entry.kind == ResourceKind::File {
            if entry.name.eq_ignore_ascii_case("ComicInfo.xml") {
                if metadata.is_some() {
                    return Err(HentaiError::validation(
                        "Conflicting directory ComicInfo files",
                    ));
                }
                let mut xml = String::new();
                access
                    .open_stream(&entry.location)?
                    .read_to_string(&mut xml)
                    .map_err(|err| HentaiError::validation(err.to_string()))?;
                metadata = Some(parse_comic_info_xml(&xml));
                continue;
            }
            files.push(entry);
        }
    }
    if files.is_empty() {
        return Ok(None);
    }
    if !files
        .iter()
        .all(|f| is_comic_image_extension(&extension_lower(Path::new(&f.name))))
    {
        return Ok(None);
    }
    let mut parsed = finalize_parsed_with(
        access,
        location,
        "dir",
        basename(Path::new(location)),
        vec![],
        crate::util::usize_to_i32(files.len()),
        None,
        None,
    )?;
    if let Some(parsed) = &mut parsed {
        if let Some(meta) = metadata {
            if !meta.title.trim().is_empty() {
                parsed.title.clone_from(&meta.title);
            }
            parsed.authors.clone_from(&meta.authors);
            parsed.description.clone_from(&meta.description);
            parsed.published_at = meta.published_at;
            parsed.metadata = Some(meta);
        }
    }
    Ok(parsed)
}

/// Parses the zip archive.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_zip_archive(
    file: &Path,
    resource_type: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    parse_zip_archive_with(local_access(), &file.to_string_lossy(), resource_type)
}

/// Parses the zip archive with.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_zip_archive_with(
    access: &dyn ResourceAccess,
    location: &str,
    resource_type: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    let stream = access.open_stream(location)?;
    let Ok(mut archive) = ZipArchive::new(BufReader::new(stream)) else {
        return Ok(None);
    };
    let mut page_count = 0i32;
    let mut comic_info_xml: Option<String> = None;
    let mut root_info = None;
    let mut nested_count = 0;
    for i in 0..archive.len() {
        let Ok(mut entry) = archive.by_index(i) else {
            return Ok(None);
        };
        let name = entry.name().replace('\\', "/");
        if entry.is_dir() || name.ends_with('/') {
            continue;
        }
        if is_comic_info_entry(&name) {
            let mut buf = String::new();
            if entry.read_to_string(&mut buf).is_ok() {
                if name.contains('/') {
                    nested_count += 1;
                    comic_info_xml = Some(buf);
                } else if root_info.replace(buf).is_some() {
                    return Err(HentaiError::validation("Conflicting root ComicInfo files"));
                }
            }
            continue;
        }
        let ext = Path::new(&name)
            .extension()
            .and_then(|e| e.to_str())
            .map_or_default(|e| format!(".{}", e.to_lowercase()));
        if is_comic_image_extension(&ext) {
            page_count += 1;
        }
    }
    if root_info.is_none() && nested_count > 1 {
        return Err(HentaiError::validation(
            "Conflicting nested ComicInfo files",
        ));
    }
    let meta = root_info
        .or(comic_info_xml)
        .as_deref()
        .map_or_default(parse_comic_info_xml);
    let title = if meta.title.trim().is_empty() {
        basename_without_extension(Path::new(location))
    } else {
        meta.title.clone()
    };
    let mut parsed = finalize_parsed_with(
        access,
        location,
        resource_type,
        title,
        meta.authors.clone(),
        page_count,
        meta.description.clone(),
        meta.published_at,
    )?;
    if let Some(parsed) = &mut parsed {
        parsed.metadata = Some(meta);
    }
    Ok(parsed)
}

fn is_comic_info_entry(name: &str) -> bool {
    name.rsplit('/')
        .next()
        .is_some_and(|base| base.eq_ignore_ascii_case("ComicInfo.xml"))
}

fn parse_comic_info_xml(xml: &str) -> crate::resource_metadata::MetadataSnapshot {
    crate::resource_metadata::read_comic_info(xml).unwrap_or_default()
}

fn extend_authors(authors: &mut Vec<String>, raw: &str) {
    for part in raw.split([',', ';']) {
        let name = part.trim();
        if name.is_empty() {
            continue;
        }
        if !authors.iter().any(|a| a == name) {
            authors.push(name.to_string());
        }
    }
}

/// Parses the file.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_file(file: &Path) -> Result<Option<ParsedResource>, HentaiError> {
    parse_file_with(local_access(), &file.to_string_lossy())
}

/// Parse a Resource using the kind reported by its access adapter.
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_resource_with(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    let Some(stat) = access.stat(location)? else {
        return Ok(None);
    };
    match stat.kind {
        ResourceKind::Dir => parse_directory_with(access, location),
        ResourceKind::File => parse_file_with(access, location),
    }
}

/// Parses the file with.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_file_with(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    let path = Path::new(location);
    let name = basename(path);
    if name.starts_with('.') {
        return Ok(None);
    }
    let ext = extension_lower(path);
    let mut parsed = match ext.as_str() {
        ".zip" => parse_zip_archive_with(access, location, "zip")?,
        ".cbz" => parse_zip_archive_with(access, location, "cbz")?,
        ".epub" => parse_epub_with(access, location)?,
        ".cbr" => parse_image_archive_with(access, location, "cbr", count_rar_images)?,
        ".rar" => parse_image_archive_with(access, location, "rar", count_rar_images)?,
        ".cb7" => parse_image_archive_with(access, location, "cb7", count_sevenz_images)?,
        ".7z" => parse_image_archive_with(access, location, "sevenz", count_sevenz_images)?,
        ".pdf" => parse_pdf_with(access, location)?,
        _ => None,
    };
    if let Some(ref mut resource) = parsed {
        crate::metadata_provider::apply_sidecar_to_parsed(access, resource)?;
    }
    Ok(parsed)
}

fn parse_path_bound_with<T>(
    access: &dyn ResourceAccess,
    location: &str,
    parse: impl FnOnce(&Path) -> Result<T, HentaiError>,
) -> Result<T, HentaiError> {
    if let Some(path) = access.local_path(location) {
        return parse(&path);
    }
    let mut stream = access.open_stream(location)?;
    let mut temp = tempfile::NamedTempFile::new()
        .map_err(|e| HentaiError::validation(format!("创建临时文件失败: {e}")))?;
    std::io::copy(&mut stream, &mut temp)
        .map_err(|e| HentaiError::remote_unreachable(format!("下载远程资源失败: {e}")))?;
    parse(temp.path())
}

fn parse_image_archive_with(
    access: &dyn ResourceAccess,
    location: &str,
    resource_type: &str,
    count_pages: impl FnOnce(&Path) -> Result<Option<i32>, HentaiError>,
) -> Result<Option<ParsedResource>, HentaiError> {
    let Some(page_count) = parse_path_bound_with(access, location, count_pages)? else {
        return Ok(None);
    };
    let mut parsed = finalize_parsed_with(
        access,
        location,
        resource_type,
        basename_without_extension(Path::new(location)),
        vec![],
        page_count,
        None,
        None,
    )?;
    if matches!(resource_type, "sevenz" | "cb7") {
        let metadata = parse_path_bound_with(
            access,
            location,
            crate::resource_metadata::read_sevenz_metadata,
        )?;
        if let (Some(parsed), Some(metadata)) = (&mut parsed, metadata) {
            if !metadata.title.trim().is_empty() {
                parsed.title.clone_from(&metadata.title);
            }
            parsed.authors.clone_from(&metadata.authors);
            parsed.description.clone_from(&metadata.description);
            parsed.published_at = metadata.published_at;
            parsed.metadata = Some(metadata);
        }
    }
    Ok(parsed)
}

/// Parses the RAR archive.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_rar_archive(
    file: &Path,
    resource_type: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    parse_image_archive_with(
        local_access(),
        &file.to_string_lossy(),
        resource_type,
        count_rar_images,
    )
}

/// Parses the sevenz archive.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_sevenz_archive(
    file: &Path,
    resource_type: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    parse_image_archive_with(
        local_access(),
        &file.to_string_lossy(),
        resource_type,
        count_sevenz_images,
    )
}

/// Parses the pdf.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_pdf(file: &Path) -> Result<Option<ParsedResource>, HentaiError> {
    parse_pdf_with(local_access(), &file.to_string_lossy())
}

fn parse_pdf_with(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    parse_path_bound_with(access, location, |file| {
        let Some(page_count) = count_pdf_pages(file)? else {
            return Ok(None);
        };
        let (title, authors, description, published_at) =
            read_pdf_embedded_meta(file).unwrap_or((None, vec![], None, None));
        let mut parsed = finalize_parsed_with(
            access,
            location,
            "pdf",
            title.unwrap_or_else(|| basename_without_extension(Path::new(location))),
            authors,
            page_count,
            description,
            published_at,
        )?;
        if let (Some(parsed), Ok(Some(metadata))) = (
            &mut parsed,
            crate::resource_metadata::read_pdf_metadata(file),
        ) {
            if !metadata.title.is_empty() {
                parsed.title.clone_from(&metadata.title);
            }
            if !metadata.authors.is_empty() {
                parsed.authors.clone_from(&metadata.authors);
            }
            if metadata.description.is_some() {
                parsed.description.clone_from(&metadata.description);
            }
            if metadata.published_at.is_some() {
                parsed.published_at = metadata.published_at;
            }
            parsed.metadata = Some(metadata);
        }
        Ok(parsed)
    })
}

/// Parses the epub.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_epub(file: &Path) -> Result<Option<ParsedResource>, HentaiError> {
    parse_epub_with(local_access(), &file.to_string_lossy())
}

/// Parses the EPUB with.
///
/// # Errors
///
/// Returns an error if the resource cannot be accessed, parsed, or verified.
pub fn parse_epub_with(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<Option<ParsedResource>, HentaiError> {
    let stream = access.open_stream(location)?;
    let Ok(mut archive) = ZipArchive::new(BufReader::new(stream)) else {
        return Ok(None);
    };
    let Ok(opf_path) = find_opf_path(&mut archive) else {
        return Ok(None);
    };
    let Ok(opf_content) = read_zip_entry_string(&mut archive, &opf_path) else {
        return Ok(None);
    };
    let meta = parse_opf_metadata(&opf_content);
    let embedded = crate::resource_metadata::read_opf(&opf_content).ok();
    let page_count = count_epub_images(&mut archive)?;
    let title = if meta.title.trim().is_empty() {
        basename_without_extension(Path::new(location))
    } else {
        meta.title
    };
    let mut parsed = finalize_parsed_with(
        access,
        location,
        "epub",
        title,
        meta.authors,
        page_count,
        meta.description,
        meta.published_at,
    )?;
    if let (Some(parsed), Some(metadata)) = (&mut parsed, embedded) {
        if !metadata.title.is_empty() {
            parsed.title.clone_from(&metadata.title);
        }
        if !metadata.authors.is_empty() {
            parsed.authors.clone_from(&metadata.authors);
        }
        if metadata.description.is_some() {
            parsed.description.clone_from(&metadata.description);
        }
        if metadata.published_at.is_some() {
            parsed.published_at = metadata.published_at;
        }
        parsed.metadata = Some(metadata);
    }
    Ok(parsed)
}

fn find_opf_path<R: std::io::Read + std::io::Seek>(
    archive: &mut ZipArchive<R>,
) -> Result<String, HentaiError> {
    let container_xml = read_zip_entry_string(archive, "META-INF/container.xml")
        .map_err(|_| HentaiError::validation("epub container.xml 缺失".to_string()))?;
    extract_container_opf_path(&container_xml)
        .ok_or_else(|| HentaiError::validation("epub OPF 路径解析失败".to_string()))
}

fn extract_container_opf_path(container_xml: &str) -> Option<String> {
    crate::resource_metadata::container_package_path(container_xml)
        .map(|path| path.replace('\\', "/"))
}

fn read_zip_entry_string<R: std::io::Read + std::io::Seek>(
    archive: &mut ZipArchive<R>,
    name: &str,
) -> Result<String, HentaiError> {
    let normalized = name.replace('\\', "/");
    let mut file = archive
        .by_name(&normalized)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    let mut buf = String::new();
    file.read_to_string(&mut buf)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    Ok(buf)
}

struct OpfMetadata {
    title: String,
    authors: Vec<String>,
    description: Option<String>,
    published_at: Option<i64>,
}

fn parse_opf_metadata(opf: &str) -> OpfMetadata {
    let mut title = String::new();
    let mut authors = Vec::new();
    let mut description = None;
    let mut published_at = None;
    for line in opf.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with("<dc:title") {
            if let Some(inner) = extract_xml_text(trimmed) {
                title = inner;
            }
        } else if trimmed.starts_with("<dc:creator") {
            if let Some(inner) = extract_xml_text(trimmed) {
                extend_authors(&mut authors, inner.trim());
            }
        } else if trimmed.starts_with("<dc:description") {
            if let Some(inner) = extract_xml_text(trimmed) {
                let t = inner.trim().to_string();
                if !t.is_empty() {
                    description = Some(t);
                }
            }
        } else if trimmed.starts_with("<dc:date") {
            if let Some(inner) = extract_xml_text(trimmed) {
                published_at = parse_iso_date_prefix_to_ms(inner.trim());
            }
        }
    }
    OpfMetadata {
        title,
        authors,
        description,
        published_at,
    }
}

fn parse_iso_date_prefix_to_ms(raw: &str) -> Option<i64> {
    if raw.len() < 10 {
        return None;
    }
    let date_part = &raw[0..10];
    let mut parts = date_part.split('-');
    let year: i32 = parts.next()?.parse().ok()?;
    let month: u32 = parts.next()?.parse().ok()?;
    let day: u32 = parts.next()?.parse().ok()?;
    date_to_utc_ms(year, month, day, 0, 0, 0)
}

fn date_to_utc_ms(
    year: i32,
    month: u32,
    day: u32,
    hour: u32,
    minute: u32,
    second: u32,
) -> Option<i64> {
    let days_from_ce = days_from_civil(year, month, day)?;
    let secs = i64::from(days_from_ce) * 86_400
        + i64::from(hour) * 3600
        + i64::from(minute) * 60
        + i64::from(second);
    UNIX_EPOCH
        .checked_add(Duration::from_secs(crate::util::i64_to_u64_nonnegative(
            secs.max(0),
        )))
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| crate::util::milliseconds_to_i64(d.as_millis()))
}

fn days_from_civil(year: i32, month: u32, day: u32) -> Option<u32> {
    if !(1..=12).contains(&month) || !(1..=31).contains(&day) {
        return None;
    }
    let y = crate::util::i32_to_u32(if month <= 2 { year - 1 } else { year });
    let era = y / 400;
    let yoe = y - era * 400;
    let doy = (153 * (if month > 2 { month - 3 } else { month + 9 }) + 2) / 5 + day - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    Some(era * 146_097 + doe - 719_468)
}

fn extract_xml_text(line: &str) -> Option<String> {
    let start = line.find('>')? + 1;
    let rest = &line[start..];
    let end = rest.find('<')?;
    Some(rest[..end].to_string())
}

fn count_epub_images<R: std::io::Read + std::io::Seek>(
    archive: &mut ZipArchive<R>,
) -> Result<i32, HentaiError> {
    let spine = collect_epub_spine_image_names(archive);
    if !spine.is_empty() {
        return Ok(crate::util::usize_to_i32(spine.len()));
    }
    let mut count = 0i32;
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
            count += 1;
        }
    }
    Ok(count)
}

#[must_use]
pub fn parsed_to_comic(parsed: &ParsedResource) -> crate::comic::ComicDto {
    let now = now_ms();
    let metadata = parsed.metadata.clone().unwrap_or_default();
    crate::comic::ComicDto {
        resource_fingerprint: None,
        comic_id: comic_id_for_path(&parsed.path),
        path: parsed.path.clone(),
        resource_type: parsed.resource_type.clone(),
        resource_size: parsed.resource_size,
        created_at: now,
        last_updated_at: now,
        title: crate::util::decode_basic_html_entities(&parsed.title),
        content_rating: if metadata.content_rating.is_empty() {
            "unknown".to_owned()
        } else {
            metadata.content_rating
        },
        page_count: parsed.page_count,
        description: parsed.description.clone(),
        published_at: parsed.published_at,
        last_read_time_ms: None,
        authors: crate::comic::author_refs_from_names(&parsed.authors),
        tags: metadata.tags,
        languages: metadata.language.into_iter().collect(),
        parodies: metadata.parodies,
        characters: metadata.characters,
        locks: crate::comic::ComicMetaLocks::default(),
        library_id: String::new(),
    }
}

pub fn normalize_roots(roots: &[String]) -> Vec<PathBuf> {
    roots
        .iter()
        .map(|r| r.trim())
        .filter(|r| !r.is_empty())
        .map(PathBuf::from)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::resource::media::can_generate_thumbnail;
    use std::fs::File;
    use std::io::Write;
    use tempfile::TempDir;
    use zip::write::SimpleFileOptions;
    use zip::ZipWriter;

    #[test]
    fn can_generate_thumbnail_includes_rar_and_cbr() {
        assert!(can_generate_thumbnail("rar"));
        assert!(can_generate_thumbnail("cbr"));
    }

    #[test]
    fn parse_zip_archive_skips_invalid_zip() {
        let temp = TempDir::new().expect("tempdir");
        let path = temp.path().join("broken.zip");
        std::fs::write(&path, b"not-a-zip").expect("write");

        let parsed = parse_zip_archive(&path, "zip").expect("parse");

        assert!(parsed.is_none());
    }

    #[test]
    fn parse_zip_archive_counts_image_entries() {
        let temp = TempDir::new().expect("tempdir");
        let path = temp.path().join("comic.cbz");
        let file = File::create(&path).expect("create");
        let mut zip = ZipWriter::new(file);
        zip.start_file("01.jpg", SimpleFileOptions::default())
            .expect("start");
        zip.write_all(b"fake-jpeg").expect("write");
        zip.start_file("02.png", SimpleFileOptions::default())
            .expect("start");
        zip.write_all(b"fake-png").expect("write");
        zip.start_file("readme.txt", SimpleFileOptions::default())
            .expect("start");
        zip.write_all(b"notes").expect("write");
        zip.finish().expect("finish");

        let parsed = parse_zip_archive(&path, "cbz")
            .expect("parse")
            .expect("resource");

        assert_eq!(parsed.resource_type, "cbz");
        assert_eq!(parsed.page_count, 2);
        assert!(parsed.resource_size > 0);
    }

    #[test]
    fn parsed_to_comic_decodes_html_entities_in_title() {
        let comic = parsed_to_comic(&ParsedResource {
            path: "/library/Fate Heaven&#039;s Feel.cbz".to_string(),
            resource_type: "cbz".to_string(),
            title: "Fate╱Stay Night Heaven&#039;s Feel - 卷04".to_string(),
            authors: vec![],
            page_count: 10,
            description: None,
            published_at: None,
            resource_size: 1024,
            metadata: None,
        });
        assert_eq!(comic.title, "Fate╱Stay Night Heaven's Feel - 卷04");
    }

    #[test]
    fn parse_comic_info_xml_reads_standard_fields() {
        let meta = parse_comic_info_xml(
            r#"<?xml version="1.0"?>
<ComicInfo>
  <Title>标题</Title>
  <Writer>作者A, 作者B</Writer>
  <Summary>概要</Summary>
  <Year>2022</Year>
  <Month>3</Month>
  <Day>9</Day>
</ComicInfo>"#,
        );
        assert_eq!(meta.title, "标题");
        assert_eq!(meta.authors, vec!["作者A", "作者B"]);
        assert_eq!(meta.description.as_deref(), Some("概要"));
        assert_eq!(
            meta.published_at,
            Some(date_to_utc_ms(2022, 3, 9, 0, 0, 0).unwrap())
        );
    }

    #[test]
    fn parse_comic_info_xml_year_only_keeps_published_at_empty() {
        let meta = parse_comic_info_xml(r#"<ComicInfo><Year>2020</Year></ComicInfo>"#);
        assert_eq!(meta.published_at, None);
    }

    #[test]
    fn parse_comic_info_xml_deduplicates_authors() {
        let meta = parse_comic_info_xml(
            r#"<ComicInfo>
  <Writer>同人</Writer>
  <Penciller>同人</Penciller>
</ComicInfo>"#,
        );
        assert_eq!(meta.authors, vec!["同人"]);
    }

    #[test]
    fn parse_comic_info_xml_excludes_translator_from_authors() {
        let meta = parse_comic_info_xml(
            r#"<ComicInfo>
  <Writer>作者</Writer>
  <Translator>译者</Translator>
</ComicInfo>"#,
        );
        assert_eq!(meta.authors, vec!["作者"]);
    }

    #[test]
    fn parse_opf_metadata_splits_creator_separators_and_deduplicates() {
        let meta = parse_opf_metadata(
            r#"<?xml version="1.0"?>
<package>
  <metadata>
    <dc:creator>作者A, 作者B</dc:creator>
    <dc:creator>作者B; 作者C</dc:creator>
  </metadata>
</package>"#,
        );
        assert_eq!(meta.authors, vec!["作者A", "作者B", "作者C"]);
    }
}
