use std::collections::HashMap;
use std::path::PathBuf;

#[cfg(not(miri))]
use rayon::prelude::*;

use crate::comic::ComicDto;
use crate::error::HentaiError;

use super::handle::SyncHandle;
use super::resource_format_category::{resource_type_enabled, ResourceFormatCategory};
use std::path::Path;

use crate::resource::{
    comic_id_for_path, extension_lower, local_access, parse_directory_with, parse_resource_with,
    read_resource_size_with, read_source_stat_with, ResourceAccess, ResourceKind,
};

pub struct ScanContext {
    pub existing_by_id: HashMap<String, ComicDto>,
    pub thumbnail_stats: HashMap<String, (i64, i64)>,
}

#[derive(Clone)]
pub struct ScanItem {
    pub path: String,
    pub resource_type: String,
    pub comic: ComicDto,
    metadata_source: ScanMetadataSource,
    pub(crate) observed_stat: Option<(i64, i64)>,
    pub(crate) content_digest: Option<String>,
}

#[derive(Clone, Copy)]
enum ScanMetadataSource {
    Resource,
    Catalog,
}

impl ScanItem {
    #[must_use]
    pub fn from_resource(comic: ComicDto) -> Self {
        Self {
            path: comic.path.clone(),
            resource_type: comic.resource_type.clone(),
            comic,
            metadata_source: ScanMetadataSource::Resource,
            observed_stat: None,
            content_digest: None,
        }
    }

    fn from_catalog(comic: ComicDto) -> Self {
        Self {
            metadata_source: ScanMetadataSource::Catalog,
            ..Self::from_resource(comic)
        }
    }

    pub(super) fn requires_catalog_record(&self) -> bool {
        matches!(self.metadata_source, ScanMetadataSource::Catalog)
    }

    pub(super) fn merge_with_catalog(
        &self,
        current: Option<&ComicDto>,
    ) -> Result<ComicDto, HentaiError> {
        let Some(current) = current else {
            return match self.metadata_source {
                ScanMetadataSource::Resource => Ok(self.comic.clone()),
                ScanMetadataSource::Catalog => Err(HentaiError::validation(format!(
                    "待复用漫画已移除，请重新同步: {}",
                    self.comic.comic_id
                ))),
            };
        };
        Ok(match self.metadata_source {
            ScanMetadataSource::Resource => {
                crate::metadata_lock::merge_kept_scan_with_existing(&self.comic, current)
            }
            ScanMetadataSource::Catalog => {
                // Reuse did not parse metadata; an old projection is not a scan value.
                let mut refreshed = current.clone();
                refreshed.path.clone_from(&self.comic.path);
                refreshed
                    .resource_type
                    .clone_from(&self.comic.resource_type);
                refreshed.resource_size = self.comic.resource_size;
                if !self.comic.library_id.is_empty() {
                    refreshed.library_id.clone_from(&self.comic.library_id);
                }
                refreshed
            }
        })
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct EnumeratedResource {
    pub location_key: String,
    pub resource_type: String,
    pub modified_ms: i64,
    pub size: i64,
}

/// Performs the roots.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub fn scan_roots(
    roots: &[PathBuf],
    ctx: &ScanContext,
    handle: &SyncHandle,
    force_full_parse: bool,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<Vec<ScanItem>, HentaiError> {
    scan_roots_excluding(roots, &[], ctx, handle, force_full_parse, enabled_groups)
}

/// Performs the roots excluding.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub fn scan_roots_excluding(
    roots: &[PathBuf],
    exclude_roots: &[String],
    ctx: &ScanContext,
    handle: &SyncHandle,
    force_full_parse: bool,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<Vec<ScanItem>, HentaiError> {
    let root_locs: Vec<String> = roots
        .iter()
        .map(|r| r.to_string_lossy().into_owned())
        .collect();
    scan_roots_with(
        local_access(),
        &root_locs,
        exclude_roots,
        ctx,
        handle,
        force_full_parse,
        enabled_groups,
    )
}

/// Performs the roots with.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub fn scan_roots_with(
    access: &dyn ResourceAccess,
    roots: &[String],
    exclude_roots: &[String],
    ctx: &ScanContext,
    handle: &SyncHandle,
    force_full_parse: bool,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<Vec<ScanItem>, HentaiError> {
    scan_with_observations(
        access,
        roots,
        exclude_roots,
        ctx,
        handle,
        force_full_parse,
        enabled_groups,
        None,
    )
}

#[allow(clippy::too_many_arguments)]
pub(super) fn scan_with_observations(
    access: &dyn ResourceAccess,
    roots: &[String],
    exclude_roots: &[String],
    ctx: &ScanContext,
    handle: &SyncHandle,
    force_full_parse: bool,
    enabled_groups: &[ResourceFormatCategory],
    mut skipped: Option<&mut Vec<EnumeratedResource>>,
) -> Result<Vec<ScanItem>, HentaiError> {
    let exclude_keys: Vec<String> = exclude_roots
        .iter()
        .map(|r| crate::comic_id::normalize_path_for_key(r))
        .filter(|k| !k.is_empty())
        .collect();
    let mut candidates: Vec<String> = Vec::new();
    for root in roots {
        if handle.is_cancelled() {
            return Ok(vec![]);
        }
        let Some(stat) = access.stat(root)? else {
            continue;
        };
        match stat.kind {
            ResourceKind::Dir => {
                collect_from_directory(
                    access,
                    root,
                    &exclude_keys,
                    &mut candidates,
                    handle,
                    enabled_groups,
                )?;
            }
            ResourceKind::File => candidates.push(root.clone()),
        }
    }
    if handle.is_cancelled() {
        return Ok(vec![]);
    }
    // Rayon/crossbeam-epoch hits Stacked Borrows under Miri; keep sequential there.
    let map_one = |path: &String| {
        if handle.is_cancelled() {
            Ok(None)
        } else {
            resolve_scan_item(access, path, ctx, force_full_parse, enabled_groups)
        }
    };
    #[cfg(miri)]
    let parsed: Vec<Result<Option<ScanItem>, HentaiError>> =
        candidates.iter().map(map_one).collect();
    #[cfg(not(miri))]
    let parsed: Vec<Result<Option<ScanItem>, HentaiError>> =
        candidates.par_iter().map(map_one).collect();
    let mut items = Vec::new();
    for (path, result) in candidates.iter().zip(parsed) {
        if let Some(item) = result? {
            items.push(item);
        } else if let Some(observations) = skipped.as_deref_mut() {
            // A valid archive without pages is visible to the cheap probe but not importable.
            if handle.is_cancelled() {
                break;
            }
            if let Some(observed) = enumerate_candidate(
                access,
                path,
                enabled_groups,
                crate::comic_id::normalize_path_for_key,
            )? {
                observations.push(observed);
            }
        }
    }
    Ok(items)
}

/// Performs the local resources.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub fn enumerate_local_resources(
    roots: &[PathBuf],
    exclude_roots: &[String],
    handle: &SyncHandle,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<Vec<EnumeratedResource>, HentaiError> {
    let root_locs: Vec<String> = roots
        .iter()
        .map(|r| r.to_string_lossy().into_owned())
        .collect();
    enumerate_resources_with(
        local_access(),
        &root_locs,
        exclude_roots,
        handle,
        enabled_groups,
        crate::comic_id::normalize_path_for_key,
    )
}

/// Performs the resources with.
///
/// # Errors
///
/// Returns an error if validation, remote access, or local persistence fails.
pub fn enumerate_resources_with(
    access: &dyn ResourceAccess,
    roots: &[String],
    exclude_roots: &[String],
    handle: &SyncHandle,
    enabled_groups: &[ResourceFormatCategory],
    normalize_key: fn(&str) -> String,
) -> Result<Vec<EnumeratedResource>, HentaiError> {
    let exclude_keys: Vec<String> = exclude_roots
        .iter()
        .map(|r| crate::comic_id::normalize_path_for_key(r))
        .filter(|k| !k.is_empty())
        .collect();
    let mut candidates: Vec<String> = Vec::new();
    for root in roots {
        if handle.is_cancelled() {
            return Ok(vec![]);
        }
        let Some(stat) = access.stat(root)? else {
            continue;
        };
        match stat.kind {
            ResourceKind::Dir => {
                collect_from_directory(
                    access,
                    root,
                    &exclude_keys,
                    &mut candidates,
                    handle,
                    enabled_groups,
                )?;
            }
            ResourceKind::File => candidates.push(root.clone()),
        }
    }
    if handle.is_cancelled() {
        return Ok(vec![]);
    }
    let mut out = Vec::new();
    for path in candidates {
        if handle.is_cancelled() {
            return Ok(out);
        }
        if let Some(resource) = enumerate_candidate(access, &path, enabled_groups, normalize_key)? {
            out.push(resource);
        }
    }
    Ok(out)
}

fn enumerate_candidate(
    access: &dyn ResourceAccess,
    path: &str,
    enabled_groups: &[ResourceFormatCategory],
    normalize_key: fn(&str) -> String,
) -> Result<Option<EnumeratedResource>, HentaiError> {
    let resource_type = match access.stat(path)? {
        Some(stat) if stat.kind == ResourceKind::Dir => {
            let Some(parsed) = parse_directory_with(access, path)? else {
                return Ok(None);
            };
            parsed.resource_type
        }
        Some(stat) if stat.kind == ResourceKind::File => {
            let Some(resource_type) = resource_type_from_file_path(path) else {
                return Ok(None);
            };
            let _ = stat;
            resource_type.to_string()
        }
        _ => return Ok(None),
    };
    if !resource_type_enabled(&resource_type, enabled_groups) {
        return Ok(None);
    }
    let Some((modified_ms, size)) = read_source_stat_with(access, path, &resource_type)? else {
        return Ok(None);
    };
    Ok(Some(EnumeratedResource {
        location_key: normalize_key(path),
        resource_type,
        modified_ms,
        size,
    }))
}

fn resource_type_from_file_path(path: &str) -> Option<&'static str> {
    let name = path.rsplit(['/', '\\']).next().unwrap_or(path);
    let ext = extension_lower(Path::new(name));
    match ext.as_str() {
        ".pdf" => Some("pdf"),
        ".epub" => Some("epub"),
        ".zip" => Some("zip"),
        ".cbz" => Some("cbz"),
        ".cbr" => Some("cbr"),
        ".rar" => Some("rar"),
        ".cb7" => Some("cb7"),
        ".7z" => Some("sevenz"),
        _ => None,
    }
}

fn is_excluded_root(location: &str, exclude_keys: &[String]) -> bool {
    let key = crate::comic_id::normalize_path_for_key(location);
    if key.is_empty() {
        return false;
    }
    exclude_keys.contains(&key)
}

fn collect_from_directory(
    access: &dyn ResourceAccess,
    dir: &str,
    exclude_keys: &[String],
    out: &mut Vec<String>,
    handle: &SyncHandle,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<(), HentaiError> {
    if handle.is_cancelled() {
        return Ok(());
    }
    if let Some(parsed) = parse_directory_with(access, dir)? {
        if resource_type_enabled(&parsed.resource_type, enabled_groups) {
            out.push(parsed.path);
        }
        return Ok(());
    }
    for entry in access.list(dir)? {
        if handle.is_cancelled() {
            return Ok(());
        }
        match entry.kind {
            ResourceKind::Dir => {
                if is_excluded_root(&entry.location, exclude_keys) {
                    continue;
                }
                collect_from_directory(
                    access,
                    &entry.location,
                    exclude_keys,
                    out,
                    handle,
                    enabled_groups,
                )?;
            }
            ResourceKind::File => out.push(entry.location),
        }
    }
    Ok(())
}

fn resolve_scan_item(
    access: &dyn ResourceAccess,
    path: &str,
    ctx: &ScanContext,
    force_full_parse: bool,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<Option<ScanItem>, HentaiError> {
    let before = access.stat(path)?;
    let result = resolve_scan_item_inner(access, path, ctx, force_full_parse, enabled_groups)?;
    let after = access.stat(path)?;
    if before != after {
        return Err(HentaiError::validation(
            "Sync source changed during inspection",
        ));
    }
    result
        .map(|mut item| {
            item.observed_stat = read_source_stat_with(access, path, &item.resource_type)?;
            Ok(item)
        })
        .transpose()
}

fn resolve_scan_item_inner(
    access: &dyn ResourceAccess,
    path: &str,
    ctx: &ScanContext,
    force_full_parse: bool,
    enabled_groups: &[ResourceFormatCategory],
) -> Result<Option<ScanItem>, HentaiError> {
    let comic_id = comic_id_for_path(path);
    if !force_full_parse {
        if let Some(existing) = ctx.existing_by_id.get(&comic_id) {
            if try_reuse_existing(access, path, existing, ctx) {
                if !resource_type_enabled(&existing.resource_type, enabled_groups) {
                    return Ok(None);
                }
                let mut comic = existing.clone();
                refresh_resource_size(access, path, &mut comic)?;
                return Ok(Some(ScanItem::from_catalog(comic)));
            }
        }
    }
    let Some(parsed) = parse_resource_with(access, path)? else {
        return Ok(None);
    };
    if !resource_type_enabled(&parsed.resource_type, enabled_groups) {
        return Ok(None);
    }
    let comic = crate::resource::parsed_to_comic(&parsed);
    Ok(Some(ScanItem::from_resource(comic)))
}

fn refresh_resource_size(
    access: &dyn ResourceAccess,
    path: &str,
    comic: &mut ComicDto,
) -> Result<(), HentaiError> {
    if let Some(size) = read_resource_size_with(access, path, &comic.resource_type)? {
        comic.resource_size = size;
    }
    Ok(())
}

fn try_reuse_existing(
    access: &dyn ResourceAccess,
    path: &str,
    existing: &ComicDto,
    ctx: &ScanContext,
) -> bool {
    if existing.path != path {
        return false;
    }
    let Ok(Some((modified_ms, size))) =
        read_source_stat_with(access, path, &existing.resource_type)
    else {
        return false;
    };
    if let Some((cached_ms, cached_size)) = ctx.thumbnail_stats.get(&existing.comic_id) {
        return *cached_ms == modified_ms && *cached_size == size;
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::comic::ComicDto;
    use crate::resource::FakeResourceAccess;
    use crate::sync::handle::create_sync_handle;
    use std::collections::HashMap;
    use std::fs::File;
    use std::io::{Cursor, Write};
    use tempfile::TempDir;
    use zip::write::SimpleFileOptions;
    use zip::ZipWriter;

    fn write_minimal_cbz(bytes: &mut Vec<u8>) {
        let mut zip = ZipWriter::new(Cursor::new(bytes));
        zip.start_file("01.jpg", SimpleFileOptions::default())
            .expect("start");
        zip.write_all(b"fake-jpeg").expect("write");
        zip.finish().expect("finish");
    }

    #[test]
    fn reuse_existing_refreshes_stale_resource_size() {
        let temp = TempDir::new().expect("tempdir");
        let path = temp.path().join("comic.cbz");
        let file = File::create(&path).expect("create");
        let mut zip = ZipWriter::new(file);
        zip.start_file("01.jpg", SimpleFileOptions::default())
            .expect("start");
        zip.write_all(b"fake-jpeg").expect("write");
        zip.finish().expect("finish");

        let path_str = path.to_string_lossy().to_string();
        let comic_id = comic_id_for_path(&path_str);
        let (modified_ms, size) = read_source_stat_with(local_access(), &path_str, "cbz")
            .expect("stat")
            .expect("source stat");
        assert!(size > 0);

        let existing = ComicDto {
            resource_fingerprint: None,
            comic_id: comic_id.clone(),
            path: path_str,
            resource_type: "cbz".to_string(),
            resource_size: 0,
            created_at: 1,
            last_updated_at: 1,
            title: "旧标题".to_string(),
            content_rating: "unknown".to_string(),
            page_count: 1,
            description: None,
            published_at: None,
            last_read_time_ms: None,
            authors: vec![],
            tags: vec![],
            languages: vec![],
            parodies: vec![],
            characters: vec![],
            locks: crate::comic::ComicMetaLocks::default(),
            library_id: String::new(),
        };
        let ctx = ScanContext {
            existing_by_id: HashMap::from([(comic_id.clone(), existing)]),
            thumbnail_stats: HashMap::from([(comic_id, (modified_ms, size))]),
        };

        let handle = create_sync_handle();
        let items =
            scan_roots(&[path], &ctx, &handle, false, &ResourceFormatCategory::ALL).expect("scan");
        assert_eq!(items.len(), 1);
        assert!(
            items[0].comic.resource_size > 0,
            "expected refreshed resource_size, got {}",
            items[0].comic.resource_size
        );
    }

    #[test]
    fn scan_roots_skips_resource_types_outside_enabled_resource_format_categories() {
        let temp = TempDir::new().expect("tempdir");
        let root = temp.path();

        let folder = root.join("image_comic");
        std::fs::create_dir(&folder).expect("mkdir");
        std::fs::write(folder.join("01.jpg"), b"fake-jpeg").expect("write jpg");

        let cbz_path = root.join("archive.cbz");
        let file = File::create(&cbz_path).expect("create");
        let mut zip = ZipWriter::new(file);
        zip.start_file("01.jpg", SimpleFileOptions::default())
            .expect("start");
        zip.write_all(b"fake-jpeg").expect("write");
        zip.finish().expect("finish");

        let ctx = ScanContext {
            existing_by_id: HashMap::new(),
            thumbnail_stats: HashMap::new(),
        };
        let handle = create_sync_handle();
        let items = scan_roots(
            &[root.to_path_buf()],
            &ctx,
            &handle,
            false,
            &[ResourceFormatCategory::Folder],
        )
        .expect("scan");

        assert_eq!(items.len(), 1);
        assert_eq!(items[0].resource_type, "dir");
    }

    #[test]
    fn fake_access_discovers_dir_and_cbz_without_disk_walk() {
        let mut cbz = Vec::new();
        write_minimal_cbz(&mut cbz);

        let mut fake = FakeResourceAccess::new();
        fake.insert_dir("/lib");
        fake.insert_dir("/lib/folder");
        fake.insert_file("/lib/folder/01.jpg", b"fake-jpeg");
        fake.insert_file("/lib/comic.cbz", cbz);

        let handle = create_sync_handle();
        let ctx = ScanContext {
            existing_by_id: HashMap::new(),
            thumbnail_stats: HashMap::new(),
        };
        let items = scan_roots_with(
            &fake,
            &["/lib".to_string()],
            &[],
            &ctx,
            &handle,
            true,
            &[
                ResourceFormatCategory::Folder,
                ResourceFormatCategory::Archive,
            ],
        )
        .expect("scan");
        let mut paths: Vec<_> = items.iter().map(|i| i.path.as_str()).collect();
        paths.sort();
        assert_eq!(paths, vec!["/lib/comic.cbz", "/lib/folder"]);
        assert!(items.iter().any(|i| i.resource_type == "dir"));
        assert!(items.iter().any(|i| i.resource_type == "cbz"));
    }
}
