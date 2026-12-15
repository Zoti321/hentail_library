//! Bounded Local Resource reads without Reader sessions or metadata writeback.
use super::page_backend::{
    open_backend, read_epub_page_limited, read_zip_page_limited, ReaderBackend,
};
use super::ResourceAccess;
use crate::error::HentaiError;
use image::ImageReader;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::io::{Cursor, Read};
use std::sync::atomic::{AtomicBool, Ordering};

#[derive(Debug, Clone, Copy)]
pub struct PageReadLimits {
    pub max_encoded_bytes: u64,
    pub max_pixels: u64,
}
impl Default for PageReadLimits {
    fn default() -> Self {
        Self {
            max_encoded_bytes: 64 * 1024 * 1024,
            max_pixels: 100_000_000,
        }
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ResourcePage {
    /// Zero-based ordinal in canonical Resource reading order.
    pub ordinal: usize,
    /// Local file, archive member name, or PDF page locator.
    pub location: String,
}
#[derive(Debug, Clone)]
pub struct ResourcePageImage {
    pub page: ResourcePage,
    pub encoded_bytes: Vec<u8>,
    pub width: u32,
    pub height: u32,
    /// SHA-256 of the exact encoded image supplied to the recognizer.
    pub image_sha256: String,
}
/// Owns an independent format handle. Never registers a Reader or touches the DB.
pub struct LocalTailPages {
    backend: ReaderBackend,
    pages: Vec<ResourcePage>,
    next: usize,
    limits: PageReadLimits,
    path: String,
    resource_type: String,
    source_revision: String,
    observed: Vec<(String, String)>,
}
impl LocalTailPages {
    /// Opens only a Local Resource. `count` must be positive.
    /// # Errors
    /// Fails for remote locations, invalid limits, cancellation or malformed Resources.
    pub fn open(
        path: &str,
        resource_type: &str,
        count: usize,
        limits: PageReadLimits,
        cancel: &AtomicBool,
    ) -> Result<Self, HentaiError> {
        check_cancel(cancel)?;
        if count == 0
            || limits.max_encoded_bytes == 0
            || limits.max_pixels == 0
            || path.contains("://")
        {
            return Err(HentaiError::validation("Local tail page count and limits must be positive; remote Resources are unsupported"));
        }
        let source_revision = resource_source_revision(path, resource_type, cancel)?;
        let backend = open_backend(path, resource_type)?.backend;
        let locations: Vec<String> = match &backend {
            ReaderBackend::Dir(dir) => dir
                .files
                .iter()
                .map(|p| p.to_string_lossy().into_owned())
                .collect(),
            ReaderBackend::Zip(zip) => {
                let mut archive = zip
                    .archive
                    .lock()
                    .map_err(|e| HentaiError::validation(e.to_string()))?;
                zip.entry_indices
                    .iter()
                    .map(|&i| {
                        archive
                            .by_index(i)
                            .map(|e| e.name().to_string())
                            .map_err(|e| HentaiError::validation(e.to_string()))
                    })
                    .collect::<Result<_, _>>()?
            }
            ReaderBackend::Epub(epub) => {
                let mut archive = epub
                    .archive
                    .lock()
                    .map_err(|e| HentaiError::validation(e.to_string()))?;
                epub.image_entries
                    .iter()
                    .map(|&i| {
                        archive
                            .by_index(i)
                            .map(|e| e.name().to_string())
                            .map_err(|e| HentaiError::validation(e.to_string()))
                    })
                    .collect::<Result<_, _>>()?
            }
            ReaderBackend::Rar(rar) => rar.entry_names.clone(),
            ReaderBackend::SevenZ(sevenz) => sevenz.entry_names.clone(),
            ReaderBackend::Pdf(pdf) => (0..pdf.page_count)
                .map(|i| format!("pdf-page:{i}"))
                .collect(),
        };
        let pages = locations
            .into_iter()
            .enumerate()
            .rev()
            .take(count)
            .map(|(ordinal, location)| ResourcePage { ordinal, location })
            .collect();
        check_cancel(cancel)?;
        if source_revision != resource_source_revision(path, resource_type, cancel)? {
            return Err(HentaiError::validation("Source changed while opening"));
        }
        Ok(Self {
            backend,
            pages,
            next: 0,
            limits,
            path: path.to_string(),
            resource_type: resource_type.to_string(),
            source_revision,
            observed: Vec::new(),
        })
    }
    #[must_use]
    pub fn source_revision(&self) -> &str {
        &self.source_revision
    }
    /// Rechecks archive bytes or directory inventory and each observed Page digest.
    /// Filesystem checks are not atomic with a future SQLite commit.
    /// # Errors
    /// Returns stale/unavailable/cancelled when evidence cannot safely be replayed.
    pub fn revalidate(&self, cancel: &AtomicBool) -> Result<(), HentaiError> {
        if self.source_revision
            != resource_source_revision(&self.path, &self.resource_type, cancel)?
        {
            return Err(HentaiError::validation("Source changed"));
        }
        if self.resource_type == "dir" {
            for (path, digest) in &self.observed {
                if &hash_file(path, cancel)? != digest {
                    return Err(HentaiError::validation("Observed Page changed"));
                }
            }
        }
        Ok(())
    }
    fn check_revision(&self, cancel: &AtomicBool) -> Result<(), HentaiError> {
        if self.source_revision
            != resource_source_revision(&self.path, &self.resource_type, cancel)?
        {
            return Err(HentaiError::validation("Source changed"));
        }
        Ok(())
    }
    #[must_use]
    pub fn page_ordinals(&self) -> Vec<usize> {
        self.pages.iter().map(|p| p.ordinal).collect()
    }
    /// Loads each requested Page once, from the end backwards, never a thumbnail.
    /// # Errors
    /// Reports cancellation, damaged images and encoded/decode resource limits.
    pub fn read_next(
        &mut self,
        cancel: &AtomicBool,
    ) -> Result<Option<ResourcePageImage>, HentaiError> {
        check_cancel(cancel)?;
        let Some(page) = self.pages.get(self.next).cloned() else {
            return Ok(None);
        };
        self.check_revision(cancel)?;
        self.next += 1;
        let bytes = match &self.backend {
            ReaderBackend::Dir(_) => {
                let file = std::fs::File::open(&page.location)
                    .map_err(|e| HentaiError::validation(e.to_string()))?;
                read_limited(file, self.limits.max_encoded_bytes)?
            }
            ReaderBackend::Zip(zip) => {
                read_zip_page_limited(zip, page.ordinal, self.limits.max_encoded_bytes)?
            }
            ReaderBackend::Epub(epub) => {
                read_epub_page_limited(epub, page.ordinal, self.limits.max_encoded_bytes)?
            }
            ReaderBackend::Rar(rar) => crate::formats::read_rar_entry_limited(
                &rar.path,
                &page.location,
                self.limits.max_encoded_bytes,
            )?,
            ReaderBackend::SevenZ(sevenz) => crate::formats::read_sevenz_entry_limited(
                &sevenz.path,
                &page.location,
                self.limits.max_encoded_bytes,
            )?,
            ReaderBackend::Pdf(pdf) => {
                crate::formats::read_pdf_page_limited(pdf, page.ordinal, self.limits.max_pixels)?
            }
        };
        if bytes.len() as u64 > self.limits.max_encoded_bytes {
            return Err(HentaiError::validation(
                "Encoded Page size exceeds recognition limit",
            ));
        }
        check_cancel(cancel)?;
        let reader = ImageReader::new(Cursor::new(&bytes))
            .with_guessed_format()
            .map_err(|e| HentaiError::validation(e.to_string()))?;
        let (width, height) = reader
            .into_dimensions()
            .map_err(|e| HentaiError::validation(e.to_string()))?;
        if u64::from(width) * u64::from(height) > self.limits.max_pixels {
            return Err(HentaiError::validation(
                "Page pixels exceed recognition limit",
            ));
        }
        let image_sha256 = format!("{:x}", Sha256::digest(&bytes));
        if self.resource_type == "dir" {
            self.observed
                .push((page.location.clone(), image_sha256.clone()));
        }
        self.check_revision(cancel)?;
        Ok(Some(ResourcePageImage {
            page,
            image_sha256,
            encoded_bytes: bytes,
            width,
            height,
        }))
    }
}
fn check_cancel(cancel: &AtomicBool) -> Result<(), HentaiError> {
    if cancel.load(Ordering::Acquire) {
        Err(HentaiError::validation("Recognition cancelled"))
    } else {
        Ok(())
    }
}
fn read_limited(reader: impl Read, max: u64) -> Result<Vec<u8>, HentaiError> {
    let mut bytes = Vec::new();
    reader
        .take(max.saturating_add(1))
        .read_to_end(&mut bytes)
        .map_err(|e| HentaiError::validation(e.to_string()))?;
    if bytes.len() as u64 > max {
        return Err(HentaiError::validation(
            "Encoded Page size exceeds recognition limit",
        ));
    }
    Ok(bytes)
}

/// Content SHA-256 for archive/PDF Resources; for directories a digest of the
/// direct canonical image inventory and stat observations, NOT proof of content
/// equality. Combine it with observed Page image hashes before conditional apply.
/// # Errors
/// Rejects remote, missing/changed sources, cancellation and sources over 8 GiB.
pub fn resource_source_revision(
    path: &str,
    resource_type: &str,
    cancel: &AtomicBool,
) -> Result<String, HentaiError> {
    check_cancel(cancel)?;
    if path.contains("://") {
        return Err(HentaiError::validation(
            "Only Local Resources are supported",
        ));
    }
    if resource_type != "dir" {
        return hash_file(path, cancel);
    }
    let mut entries = super::local_access().list(path)?;
    entries.retain(|entry| {
        entry.kind == super::ResourceKind::File
            && super::is_comic_image_extension(&super::extension_lower(std::path::Path::new(
                &entry.name,
            )))
    });
    entries.sort_by(|a, b| a.location.cmp(&b.location));
    let mut digest = Sha256::new();
    for entry in entries {
        check_cancel(cancel)?;
        let stat = super::local_access()
            .stat(&entry.location)?
            .ok_or_else(|| HentaiError::validation("Source disappeared"))?;
        digest.update((entry.location.len() as u64).to_le_bytes());
        digest.update(entry.location.as_bytes());
        digest.update(stat.size.to_le_bytes());
        digest.update(stat.modified_ms.to_le_bytes());
    }
    Ok(format!("{:x}", digest.finalize()))
}
fn hash_file(path: &str, cancel: &AtomicBool) -> Result<String, HentaiError> {
    let mut file = std::fs::File::open(path).map_err(|e| HentaiError::validation(e.to_string()))?;
    let mut digest = Sha256::new();
    let mut buffer = vec![0u8; 65536];
    let mut size = 0u64;
    loop {
        check_cancel(cancel)?;
        let count = file
            .read(&mut buffer)
            .map_err(|e| HentaiError::validation(e.to_string()))?;
        if count == 0 {
            break;
        }
        size += count as u64;
        if size > 8 * 1024 * 1024 * 1024 {
            return Err(HentaiError::validation(
                "Resource exceeds recognition size limit",
            ));
        }
        digest.update(&buffer[..count]);
    }
    Ok(format!("{:x}", digest.finalize()))
}
