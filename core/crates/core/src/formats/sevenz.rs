use std::fs::File;
use std::io::Read;
use std::path::{Path, PathBuf};

use sevenz_rust::{Archive, Password, SevenZReader};

use crate::error::HentaiError;

use super::{is_comic_image_name, map_archive_err, map_reader_err, sort_archive_entry_names};

pub struct SevenZBackend {
    pub path: PathBuf,
    pub entry_names: Vec<String>,
    pub(crate) remote_temp: Option<tempfile::NamedTempFile>,
}

/// Counts the sevenz images.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn count_sevenz_images(file: &Path) -> Result<Option<i32>, HentaiError> {
    let names = list_sevenz_image_names(file)?;
    if names.is_empty() {
        return Ok(None);
    }
    Ok(Some(crate::util::usize_to_i32(names.len())))
}

/// Opens the sevenz backend.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn open_sevenz_backend(file: &Path) -> Result<SevenZBackend, HentaiError> {
    let entry_names = list_sevenz_image_names(file)?;
    if entry_names.is_empty() {
        return Err(HentaiError::reader_invalid_content(format!(
            "压缩包内无漫画图片: {}",
            file.display()
        )));
    }
    Ok(SevenZBackend {
        path: file.to_path_buf(),
        entry_names,
        remote_temp: None,
    })
}

/// Opens the sevenz backend kept.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn open_sevenz_backend_kept(
    file: &Path,
    keep: tempfile::NamedTempFile,
) -> Result<SevenZBackend, HentaiError> {
    let mut backend = open_sevenz_backend(file)?;
    backend.remote_temp = Some(keep);
    Ok(backend)
}

/// Reads the sevenz page.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn read_sevenz_page(
    backend: &SevenZBackend,
    page_index: usize,
) -> Result<Vec<u8>, HentaiError> {
    let target = backend.entry_names.get(page_index).ok_or_else(|| {
        HentaiError::reader_invalid_content(format!(
            "页索引越界: index={page_index} count={}",
            backend.entry_names.len()
        ))
    })?;
    read_sevenz_entry(&backend.path, target)
}

pub(crate) fn list_sevenz_image_names(file: &Path) -> Result<Vec<String>, HentaiError> {
    let mut reader = File::open(file).map_err(|e| map_archive_err("7z 打开失败", e))?;
    let len = reader
        .metadata()
        .map_err(|e| map_archive_err("7z stat 失败", e))?
        .len();
    let archive =
        Archive::read(&mut reader, len, &[]).map_err(|e| map_archive_err("7z 解析失败", e))?;
    let mut names = Vec::new();
    for entry in &archive.files {
        if entry.is_directory() {
            continue;
        }
        let name = entry.name().to_string();
        if is_comic_image_name(&name) {
            names.push(name);
        }
    }
    Ok(sort_archive_entry_names(names))
}

/// Every non-directory member name (images and non-images), natural order by basename.
pub(crate) fn list_sevenz_member_names(file: &Path) -> Result<Vec<String>, HentaiError> {
    let mut reader = File::open(file).map_err(|e| map_archive_err("7z 打开失败", e))?;
    let len = reader
        .metadata()
        .map_err(|e| map_archive_err("7z stat 失败", e))?
        .len();
    let archive =
        Archive::read(&mut reader, len, &[]).map_err(|e| map_archive_err("7z 解析失败", e))?;
    let names = archive
        .files
        .iter()
        .filter(|entry| !entry.is_directory())
        .map(|entry| entry.name().to_string())
        .collect();
    Ok(sort_archive_entry_names(names))
}

pub(crate) fn read_sevenz_entry(file: &Path, target_name: &str) -> Result<Vec<u8>, HentaiError> {
    read_sevenz_entry_limited(file, target_name, u64::MAX)
}
pub(crate) fn read_sevenz_entry_limited(
    file: &Path,
    target_name: &str,
    limit: u64,
) -> Result<Vec<u8>, HentaiError> {
    let mut reader = SevenZReader::open(file, Password::empty())
        .map_err(|e| map_reader_err("7z 打开失败", e))?;
    let mut found = None;
    reader
        .for_each_entries(|entry, data| {
            if entry.is_directory() {
                return Ok(true);
            }
            if entry.name() == target_name {
                let mut buf = Vec::new();
                data.take(limit.saturating_add(1))
                    .read_to_end(&mut buf)
                    .map_err(sevenz_rust::Error::io)?;
                if buf.len() as u64 > limit {
                    return Err(sevenz_rust::Error::io(std::io::Error::other(
                        "Page exceeds encoded byte limit",
                    )));
                }
                found = Some(buf);
                return Ok(false);
            }
            Ok(true)
        })
        .map_err(|e| map_reader_err("7z 解压失败", e))?;
    found.ok_or_else(|| {
        HentaiError::reader_invalid_content(format!("7z 内未找到条目: {target_name}"))
    })
}

/// Single pass over members: `visit` receives each wanted non-directory member with its bytes.
pub(crate) fn visit_sevenz_members(
    file: &Path,
    wants: impl Fn(&str) -> bool,
    mut visit: impl FnMut(&str, Vec<u8>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let mut reader = SevenZReader::open(file, Password::empty())
        .map_err(|e| map_reader_err("7z 打开失败", e))?;
    let mut failure = None;
    reader
        .for_each_entries(|entry, data| {
            if entry.is_directory() || !wants(entry.name()) {
                return Ok(true);
            }
            let mut buf = Vec::new();
            data.read_to_end(&mut buf).map_err(sevenz_rust::Error::io)?;
            if let Err(e) = visit(entry.name(), buf) {
                failure = Some(e);
                return Ok(false);
            }
            Ok(true)
        })
        .map_err(|e| map_reader_err("7z 解压失败", e))?;
    failure.map_or(Ok(()), Err)
}
