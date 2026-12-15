use std::path::{Path, PathBuf};

use unrar_ng::Archive;

use crate::error::HentaiError;

use crate::resource::basename_without_extension;

use super::{is_comic_image_name, map_archive_err, map_reader_err, sort_archive_entry_names};

pub struct RarBackend {
    pub path: PathBuf,
    pub entry_names: Vec<String>,
    pub(crate) remote_temp: Option<tempfile::NamedTempFile>,
}

/// Counts the RAR images.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn count_rar_images(file: &Path) -> Result<Option<i32>, HentaiError> {
    let names = list_rar_image_names(file)?;
    if names.is_empty() {
        return Ok(None);
    }
    Ok(Some(crate::util::usize_to_i32(names.len())))
}

/// Opens the RAR backend.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn open_rar_backend(file: &Path) -> Result<RarBackend, HentaiError> {
    let entry_names = list_rar_image_names(file)?;
    if entry_names.is_empty() {
        return Err(HentaiError::reader_invalid_content(format!(
            "压缩包内无漫画图片: {}",
            file.display()
        )));
    }
    Ok(RarBackend {
        path: file.to_path_buf(),
        entry_names,
        remote_temp: None,
    })
}

/// Opens the RAR backend kept.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn open_rar_backend_kept(
    file: &Path,
    keep: tempfile::NamedTempFile,
) -> Result<RarBackend, HentaiError> {
    let mut backend = open_rar_backend(file)?;
    backend.remote_temp = Some(keep);
    Ok(backend)
}

/// Reads the RAR cover bytes.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn read_rar_cover_bytes(file: &Path) -> Result<Option<Vec<u8>>, HentaiError> {
    let names = list_rar_image_names(file)?;
    if names.is_empty() {
        return Ok(None);
    }
    let chosen = names
        .iter()
        .find(|name| {
            let normalized = name.replace('\\', "/");
            basename_without_extension(Path::new(&normalized)).eq_ignore_ascii_case("cover")
        })
        .unwrap_or(&names[0]);
    read_rar_entry(file, chosen).map(Some)
}

/// Reads the RAR page.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn read_rar_page(backend: &RarBackend, page_index: usize) -> Result<Vec<u8>, HentaiError> {
    let target = backend.entry_names.get(page_index).ok_or_else(|| {
        HentaiError::reader_invalid_content(format!(
            "页索引越界: index={page_index} count={}",
            backend.entry_names.len()
        ))
    })?;
    read_rar_entry(&backend.path, target)
}

pub(crate) fn list_rar_image_names(file: &Path) -> Result<Vec<String>, HentaiError> {
    let archive = Archive::new(file)
        .open_for_listing()
        .map_err(|e| map_archive_err("rar 列表失败", e))?;
    let mut names = Vec::new();
    for entry in archive {
        let header = entry.map_err(|e| map_archive_err("rar 条目读取失败", e))?;
        if header.is_directory() {
            continue;
        }
        let name = header.filename.to_string_lossy().to_string();
        if is_comic_image_name(&name) {
            names.push(name);
        }
    }
    Ok(sort_archive_entry_names(names))
}

/// Every non-directory member name (images and non-images), natural order by basename.
pub(crate) fn list_rar_member_names(file: &Path) -> Result<Vec<String>, HentaiError> {
    let archive = Archive::new(file)
        .open_for_listing()
        .map_err(|e| map_archive_err("rar 列表失败", e))?;
    let mut names = Vec::new();
    for entry in archive {
        let header = entry.map_err(|e| map_archive_err("rar 条目读取失败", e))?;
        if !header.is_directory() {
            names.push(header.filename.to_string_lossy().to_string());
        }
    }
    Ok(sort_archive_entry_names(names))
}

pub(crate) fn read_rar_entry(file: &Path, target_name: &str) -> Result<Vec<u8>, HentaiError> {
    read_rar_entry_limited(file, target_name, u64::MAX)
}
pub(crate) fn read_rar_entry_limited(
    file: &Path,
    target_name: &str,
    limit: u64,
) -> Result<Vec<u8>, HentaiError> {
    let mut archive = Archive::new(file)
        .open_for_processing()
        .map_err(|e| map_reader_err("rar 打开失败", e))?;
    loop {
        let Some(header) = archive
            .read_header()
            .map_err(|e| map_reader_err("rar 读取头失败", e))?
        else {
            break;
        };
        if header.entry().is_directory() {
            archive = header
                .skip()
                .map_err(|e| map_reader_err("rar 跳过目录失败", e))?;
            continue;
        }
        let name = header.entry().filename.to_string_lossy();
        if name == target_name {
            if header.entry().unpacked_size > limit {
                return Err(HentaiError::validation("Page exceeds encoded byte limit"));
            }
            let (data, _) = header
                .read()
                .map_err(|e| map_reader_err("rar 读取条目失败", e))?;
            return Ok(data);
        }
        archive = header
            .skip()
            .map_err(|e| map_reader_err("rar 跳过条目失败", e))?;
    }
    Err(HentaiError::reader_invalid_content(format!(
        "rar 内未找到条目: {target_name}"
    )))
}

/// Single pass over members: `visit` receives each wanted non-directory member with its bytes.
pub(crate) fn visit_rar_members(
    file: &Path,
    wants: impl Fn(&str) -> bool,
    mut visit: impl FnMut(&str, Vec<u8>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let mut archive = Archive::new(file)
        .open_for_processing()
        .map_err(|e| map_reader_err("rar 打开失败", e))?;
    loop {
        let Some(header) = archive
            .read_header()
            .map_err(|e| map_reader_err("rar 读取头失败", e))?
        else {
            return Ok(());
        };
        let name = header.entry().filename.to_string_lossy().to_string();
        if header.entry().is_directory() || !wants(&name) {
            archive = header
                .skip()
                .map_err(|e| map_reader_err("rar 跳过条目失败", e))?;
            continue;
        }
        let (data, next) = header
            .read()
            .map_err(|e| map_reader_err("rar 读取条目失败", e))?;
        visit(&name, data)?;
        archive = next;
    }
}
