use std::io::{BufReader, Read};
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use zip::ZipArchive;

use crate::comic_id::normalize_path_for_key;
use crate::error::HentaiError;
use crate::formats::{
    open_pdf_backend, open_pdf_backend_kept, open_rar_backend, open_rar_backend_kept,
    open_sevenz_backend, open_sevenz_backend_kept, PdfBackend, RarBackend, SevenZBackend,
};
use crate::resource::{
    basename, collect_epub_spine_image_names, extension_lower, is_comic_image_extension,
    local_access, ResourceAccess, ResourceKind, ResourceStat, ResourceStream,
};
use crate::sync::remote::normalize_remote_location_key;
use crate::util::natural_sort::compare_filename_natural;

type StreamArchive = ZipArchive<BufReader<ResourceStream>>;

pub enum ReaderBackend {
    Dir(DirBackend),
    Zip(ZipBackend),
    Epub(EpubBackend),
    Rar(RarBackend),
    SevenZ(SevenZBackend),
    Pdf(PdfBackend),
}

pub struct OpenedReaderBackend {
    pub(crate) backend: ReaderBackend,
    pub(crate) source_stat: ResourceStat,
    pub(crate) local_source: Option<PathBuf>,
}

pub struct DirBackend {
    pub files: Vec<PathBuf>,
}

pub struct ZipBackend {
    pub archive: Mutex<StreamArchive>,
    pub entry_indices: Vec<usize>,
}

pub struct EpubBackend {
    pub archive: Mutex<StreamArchive>,
    pub image_entries: Vec<usize>,
}

#[tracing::instrument(err, fields(resource_type, path))]
/// Opens the backend.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn open_backend(path: &str, resource_type: &str) -> Result<OpenedReaderBackend, HentaiError> {
    open_backend_with(local_access(), path, resource_type)
}

/// Opens the backend with.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn open_backend_with(
    access: &dyn ResourceAccess,
    path: &str,
    resource_type: &str,
) -> Result<OpenedReaderBackend, HentaiError> {
    tracing::debug!(resource_type, "opening reader backend");
    let normalized = normalize_reader_location(path);
    if normalized.is_empty() {
        return Err(HentaiError::reader_kind_mismatch("path 为空"));
    }
    let Some(stat) = access.stat(&normalized)? else {
        return Err(HentaiError::reader_not_found(&normalized));
    };
    let backend = match resource_type {
        "dir" => {
            if stat.kind != ResourceKind::Dir {
                return Err(HentaiError::reader_kind_mismatch(format!(
                    "资源类型与路径不一致: path={normalized} expected=dir 期望目录"
                )));
            }
            Ok(ReaderBackend::Dir(open_dir(access, &normalized)?))
        }
        "zip" | "cbz" => {
            ensure_file_kind(stat.kind, &normalized, resource_type)?;
            ensure_extension(Path::new(&normalized), resource_type)?;
            Ok(ReaderBackend::Zip(open_zip(access, &normalized)?))
        }
        "epub" => {
            ensure_file_kind(stat.kind, &normalized, "epub")?;
            ensure_extension(Path::new(&normalized), "epub")?;
            Ok(ReaderBackend::Epub(open_epub(access, &normalized)?))
        }
        "cbr" | "rar" => {
            ensure_file_kind(stat.kind, &normalized, resource_type)?;
            ensure_extension(Path::new(&normalized), resource_type)?;
            open_path_bound_rar(access, &normalized)
        }
        "cb7" | "sevenz" => {
            ensure_file_kind(stat.kind, &normalized, resource_type)?;
            ensure_extension(Path::new(&normalized), resource_type)?;
            open_path_bound_sevenz(access, &normalized)
        }
        "pdf" => {
            ensure_file_kind(stat.kind, &normalized, "pdf")?;
            ensure_extension(Path::new(&normalized), "pdf")?;
            open_path_bound_pdf(access, &normalized)
        }
        other => Err(HentaiError::reader_unsupported_type(other)),
    }?;
    let local_source = if stat.kind == ResourceKind::File {
        if access.stat(&normalized)?.as_ref() != Some(&stat) {
            return Err(HentaiError::reader_invalid_content(
                "打开期间源文件已改变，请重新打开",
            ));
        }
        access.local_path(&normalized)
    } else {
        None
    };
    Ok(OpenedReaderBackend {
        backend,
        source_stat: stat,
        local_source,
    })
}

fn ensure_file_kind(
    kind: ResourceKind,
    location: &str,
    resource_type: &str,
) -> Result<(), HentaiError> {
    if kind != ResourceKind::File {
        return Err(HentaiError::reader_kind_mismatch(format!(
            "资源类型与路径不一致: path={location} expected={resource_type} 期望文件"
        )));
    }
    Ok(())
}

fn ensure_extension(path: &Path, resource_type: &str) -> Result<(), HentaiError> {
    let ext = extension_lower(path);
    let expected = match resource_type {
        "zip" => ".zip",
        "cbz" => ".cbz",
        "epub" => ".epub",
        "cbr" => ".cbr",
        "rar" => ".rar",
        "cb7" => ".cb7",
        "sevenz" => ".7z",
        "pdf" => ".pdf",
        other => return Err(HentaiError::reader_unsupported_type(other)),
    };
    if ext != expected {
        return Err(HentaiError::reader_kind_mismatch(format!(
            "资源类型与路径不一致: path={} expected={resource_type} 扩展名推断为 {ext}",
            path.display()
        )));
    }
    Ok(())
}

fn open_dir(access: &dyn ResourceAccess, dir: &str) -> Result<DirBackend, HentaiError> {
    let mut files = Vec::new();
    for entry in access.list(dir)? {
        if entry.kind == ResourceKind::File
            && is_comic_image_extension(&extension_lower(Path::new(&entry.name)))
        {
            files.push(PathBuf::from(entry.location));
        }
    }
    files.sort_by(|a, b| compare_filename_natural(&basename(a), &basename(b)));
    if files.is_empty() {
        return Err(HentaiError::reader_invalid_content(format!(
            "目录内无漫画图片: {dir}"
        )));
    }
    Ok(DirBackend { files })
}

fn open_zip(access: &dyn ResourceAccess, location: &str) -> Result<ZipBackend, HentaiError> {
    let stream = access
        .open_stream(location)
        .map_err(|e| HentaiError::reader_not_found(e.message))?;
    let mut archive = ZipArchive::new(BufReader::new(stream))
        .map_err(|_| HentaiError::reader_invalid_content(format!("无法解码 ZIP: {location}")))?;
    let mut entries: Vec<(usize, String)> = Vec::new();
    for i in 0..archive.len() {
        let entry = archive
            .by_index(i)
            .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
        let name = entry.name().replace('\\', "/");
        if entry.is_dir() || name.ends_with('/') {
            continue;
        }
        let ext = Path::new(&name)
            .extension()
            .and_then(|e| e.to_str())
            .map_or_default(|e| format!(".{}", e.to_lowercase()));
        if is_comic_image_extension(&ext) {
            entries.push((i, name));
        }
    }
    entries.sort_by(|a, b| {
        compare_filename_natural(&basename(Path::new(&a.1)), &basename(Path::new(&b.1)))
    });
    let entry_indices: Vec<usize> = entries.into_iter().map(|(i, _)| i).collect();
    if entry_indices.is_empty() {
        return Err(HentaiError::reader_invalid_content(format!(
            "压缩包内无漫画图片: {location}"
        )));
    }
    Ok(ZipBackend {
        archive: Mutex::new(archive),
        entry_indices,
    })
}

fn open_epub(access: &dyn ResourceAccess, location: &str) -> Result<EpubBackend, HentaiError> {
    let stream = access
        .open_stream(location)
        .map_err(|e| HentaiError::reader_not_found(e.message))?;
    let mut archive = ZipArchive::new(BufReader::new(stream))
        .map_err(|_| HentaiError::reader_invalid_content(format!("无法解析 EPUB: {location}")))?;
    let image_entries = collect_epub_image_indices(&mut archive)?;
    if image_entries.is_empty() {
        return Err(HentaiError::reader_invalid_content(format!(
            "EPUB 内无图片: {location}"
        )));
    }
    Ok(EpubBackend {
        archive: Mutex::new(archive),
        image_entries,
    })
}

pub(crate) fn normalize_reader_location_for_session(path: &str) -> String {
    normalize_reader_location(path)
}

fn normalize_reader_location(path: &str) -> String {
    let trimmed = path.trim();
    let lower = trimmed.to_ascii_lowercase();
    if lower.starts_with("http://") || lower.starts_with("https://") {
        normalize_remote_location_key(trimmed)
    } else {
        normalize_path_for_key(trimmed)
    }
}

fn materialize_source(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<tempfile::NamedTempFile, HentaiError> {
    let mut stream = access
        .open_stream(location)
        .map_err(|e| HentaiError::reader_not_found(e.message))?;
    let mut temp = tempfile::NamedTempFile::new()
        .map_err(|e| HentaiError::validation(format!("创建临时文件失败: {e}")))?;
    std::io::copy(&mut stream, &mut temp)
        .map_err(|e| HentaiError::remote_unreachable(format!("下载远程资源失败: {e}")))?;
    Ok(temp)
}

fn open_path_bound_pdf(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<ReaderBackend, HentaiError> {
    if let Some(path) = access.local_path(location) {
        Ok(ReaderBackend::Pdf(open_pdf_backend(&path)?))
    } else {
        let temp = materialize_source(access, location)?;
        let path = temp.path().to_path_buf();
        let backend = open_pdf_backend_kept(&path, temp)?;
        Ok(ReaderBackend::Pdf(backend))
    }
}

fn open_path_bound_rar(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<ReaderBackend, HentaiError> {
    if let Some(path) = access.local_path(location) {
        Ok(ReaderBackend::Rar(open_rar_backend(&path)?))
    } else {
        let temp = materialize_source(access, location)?;
        let path = temp.path().to_path_buf();
        let backend = open_rar_backend_kept(&path, temp)?;
        Ok(ReaderBackend::Rar(backend))
    }
}

fn open_path_bound_sevenz(
    access: &dyn ResourceAccess,
    location: &str,
) -> Result<ReaderBackend, HentaiError> {
    if let Some(path) = access.local_path(location) {
        Ok(ReaderBackend::SevenZ(open_sevenz_backend(&path)?))
    } else {
        let temp = materialize_source(access, location)?;
        let path = temp.path().to_path_buf();
        let backend = open_sevenz_backend_kept(&path, temp)?;
        Ok(ReaderBackend::SevenZ(backend))
    }
}

fn collect_epub_image_indices(archive: &mut StreamArchive) -> Result<Vec<usize>, HentaiError> {
    let mut name_to_index: std::collections::HashMap<String, usize> =
        std::collections::HashMap::new();
    let mut all_images: Vec<(usize, String)> = Vec::new();
    for i in 0..archive.len() {
        let entry = archive
            .by_index(i)
            .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
        let name = entry.name().replace('\\', "/");
        if entry.is_dir() || name.ends_with('/') {
            continue;
        }
        let ext = Path::new(&name)
            .extension()
            .and_then(|e| e.to_str())
            .map_or_default(|e| format!(".{}", e.to_lowercase()));
        if is_comic_image_extension(&ext) {
            name_to_index.insert(name.clone(), i);
            all_images.push((i, name));
        }
    }

    let spine_names = collect_epub_spine_image_names(archive);
    if !spine_names.is_empty() {
        let mut indices = Vec::with_capacity(spine_names.len());
        for name in spine_names {
            if let Some(idx) = name_to_index.get(&name) {
                indices.push(*idx);
            }
        }
        if !indices.is_empty() {
            return Ok(indices);
        }
    }

    // OPF/spine 不可用时回退：按文件名自然序（与 ZIP/目录后端一致）。
    all_images.sort_by(|a, b| {
        compare_filename_natural(&basename(Path::new(&a.1)), &basename(Path::new(&b.1)))
    });
    Ok(all_images.into_iter().map(|(i, _)| i).collect())
}

/// Reads the zip page.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn read_zip_page(backend: &ZipBackend, page_index: usize) -> Result<Vec<u8>, HentaiError> {
    read_zip_page_limited(backend, page_index, u64::MAX)
}

pub(crate) fn read_zip_page_limited(
    backend: &ZipBackend,
    page_index: usize,
    limit: u64,
) -> Result<Vec<u8>, HentaiError> {
    let idx = *backend.entry_indices.get(page_index).ok_or_else(|| {
        HentaiError::reader_invalid_content(format!(
            "页索引越界: index={page_index} count={}",
            backend.entry_indices.len()
        ))
    })?;
    let mut archive = backend
        .archive
        .lock()
        .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
    let entry = archive
        .by_index(idx)
        .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
    if entry.size() > limit {
        return Err(HentaiError::validation("Page exceeds encoded byte limit"));
    }
    let mut buf = Vec::new();
    entry
        .take(limit.saturating_add(1))
        .read_to_end(&mut buf)
        .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
    if buf.len() as u64 > limit {
        return Err(HentaiError::validation("Page exceeds encoded byte limit"));
    }
    Ok(buf)
}

/// Reads the EPUB page.
///
/// # Errors
///
/// Returns an error if the resource cannot be opened, decoded, or read.
pub fn read_epub_page(backend: &EpubBackend, page_index: usize) -> Result<Vec<u8>, HentaiError> {
    read_epub_page_limited(backend, page_index, u64::MAX)
}

pub(crate) fn read_epub_page_limited(
    backend: &EpubBackend,
    page_index: usize,
    limit: u64,
) -> Result<Vec<u8>, HentaiError> {
    let idx = *backend.image_entries.get(page_index).ok_or_else(|| {
        HentaiError::reader_invalid_content(format!(
            "页索引越界: index={page_index} count={}",
            backend.image_entries.len()
        ))
    })?;
    let mut archive = backend
        .archive
        .lock()
        .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
    let entry = archive
        .by_index(idx)
        .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
    if entry.size() > limit {
        return Err(HentaiError::validation("Page exceeds encoded byte limit"));
    }
    let mut buf = Vec::new();
    entry
        .take(limit.saturating_add(1))
        .read_to_end(&mut buf)
        .map_err(|e| HentaiError::reader_invalid_content(e.to_string()))?;
    if buf.len() as u64 > limit {
        return Err(HentaiError::validation("Page exceeds encoded byte limit"));
    }
    Ok(buf)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::error::HentaiErrorCode;
    use crate::resource::FakeResourceAccess;
    use std::collections::VecDeque;
    use std::io::{Cursor, Write};
    use zip::write::SimpleFileOptions;
    use zip::ZipWriter;

    const VERSIONED_SOURCE: &str = "https://nas.example/dav/version.cbz";

    struct ScriptedOpenStat {
        access: FakeResourceAccess,
        stats: Mutex<VecDeque<Result<Option<ResourceStat>, HentaiError>>>,
        calls: Mutex<Vec<&'static str>>,
    }

    impl ResourceAccess for ScriptedOpenStat {
        fn local_path(&self, location: &str) -> Option<PathBuf> {
            self.access.local_path(location)
        }

        fn list(&self, location: &str) -> Result<Vec<crate::resource::ResourceEntry>, HentaiError> {
            self.access.list(location)
        }

        fn stat(&self, _location: &str) -> Result<Option<ResourceStat>, HentaiError> {
            self.calls.lock().expect("calls").push("stat");
            self.stats
                .lock()
                .expect("stats")
                .pop_front()
                .expect("unexpected stat retry")
        }

        fn open_stream(&self, location: &str) -> Result<ResourceStream, HentaiError> {
            self.calls.lock().expect("calls").push("open_stream");
            self.access.open_stream(location)
        }
    }

    fn scripted_open_stat(
        after_open: impl FnOnce(&ResourceStat) -> Result<Option<ResourceStat>, HentaiError>,
    ) -> (ScriptedOpenStat, ResourceStat) {
        let mut bytes = Vec::new();
        {
            let mut zip = ZipWriter::new(Cursor::new(&mut bytes));
            zip.start_file("001.jpg", SimpleFileOptions::default())
                .expect("start");
            zip.write_all(b"snapshot-page").expect("write");
            zip.finish().expect("finish");
        }
        let mut access = FakeResourceAccess::new();
        access.insert_file(VERSIONED_SOURCE, bytes);
        access.set_modified_ms(VERSIONED_SOURCE, 1234);
        let before = access
            .stat(VERSIONED_SOURCE)
            .expect("stat")
            .expect("source");
        let stats = VecDeque::from([Ok(Some(before.clone())), after_open(&before)]);
        (
            ScriptedOpenStat {
                access,
                stats: Mutex::new(stats),
                calls: Mutex::new(Vec::new()),
            },
            before,
        )
    }

    fn assert_open_checked_once(access: &ScriptedOpenStat) {
        assert_eq!(
            *access.calls.lock().expect("calls"),
            ["stat", "open_stream", "stat"]
        );
        assert!(access.stats.lock().expect("stats").is_empty());
    }

    fn assert_changed_source_rejected(change: impl FnOnce(&mut ResourceStat)) {
        let (access, _) = scripted_open_stat(|before| {
            let mut after = before.clone();
            change(&mut after);
            Ok(Some(after))
        });
        let error = open_backend_with(&access, VERSIONED_SOURCE, "cbz")
            .err()
            .expect("changed source must reject the opened backend");
        assert_eq!(error.code, HentaiErrorCode::ReaderInvalidContent);
        assert_open_checked_once(&access);
    }

    #[test]
    fn source_kind_change_during_open_is_rejected_without_retry() {
        assert_changed_source_rejected(|stat| stat.kind = ResourceKind::Dir);
    }

    #[test]
    fn source_mtime_change_during_open_is_rejected_without_retry() {
        assert_changed_source_rejected(|stat| stat.modified_ms += 1);
    }

    #[test]
    fn source_size_change_during_open_is_rejected_without_retry() {
        assert_changed_source_rejected(|stat| stat.size += 1);
    }

    #[test]
    fn source_missing_after_stream_open_is_rejected_without_retry() {
        let (access, _) = scripted_open_stat(|_| Ok(None));
        let error = open_backend_with(&access, VERSIONED_SOURCE, "cbz")
            .err()
            .expect("missing source must reject the opened backend");
        assert_eq!(error.code, HentaiErrorCode::ReaderInvalidContent);
        assert_open_checked_once(&access);
    }

    #[test]
    fn post_open_stat_failure_preserves_the_original_error_without_retry() {
        let mut original = HentaiError::remote_auth_failed("post-open stat rejected");
        original.context = Some("scripted second stat".to_string());
        let (access, _) = scripted_open_stat(|_| Err(original.clone()));
        let error = open_backend_with(&access, VERSIONED_SOURCE, "cbz")
            .err()
            .expect("stat error must reject the opened backend");
        assert_eq!(error.code, original.code);
        assert_eq!(error.message, original.message);
        assert_eq!(error.context, original.context);
        assert_open_checked_once(&access);
    }

    #[test]
    fn stable_open_returns_the_source_metadata_and_owned_stream_backend() {
        let (access, before) = scripted_open_stat(|stat| Ok(Some(stat.clone())));
        let opened = open_backend_with(&access, VERSIONED_SOURCE, "cbz").expect("open");
        assert_eq!(opened.source_stat, before);
        assert_eq!(opened.local_source, None);
        let ReaderBackend::Zip(zip) = opened.backend else {
            panic!("expected zip backend");
        };
        assert_eq!(read_zip_page(&zip, 0).expect("page"), b"snapshot-page");
        assert_open_checked_once(&access);
    }

    #[test]
    fn path_bound_snapshot_uses_stream_capability_instead_of_location_scheme() {
        // Prebuilt fixture: sevenz_rust's LZMA encoder hits Stacked Borrows UB under Miri.
        const CB7: &[u8] = include_bytes!(concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/tests/fixtures/snapshot_page.cb7"
        ));
        let location = "/memory/source.cb7";
        let mut access = FakeResourceAccess::new();
        access.insert_file(location, CB7.to_vec());
        let opened = open_backend_with(&access, location, "cb7").expect("open snapshot");
        assert!(opened.local_source.is_none());
        access.insert_file(location, b"replaced-source");
        let ReaderBackend::SevenZ(backend) = opened.backend else {
            panic!("expected 7z backend");
        };
        assert_eq!(
            crate::formats::read_sevenz_page(&backend, 0).expect("page"),
            b"snapshot-page"
        );
    }

    #[test]
    fn fake_open_stream_feeds_zip_backend() {
        let mut bytes = Vec::new();
        {
            let mut zip = ZipWriter::new(Cursor::new(&mut bytes));
            zip.start_file("01.jpg", SimpleFileOptions::default())
                .expect("start");
            zip.write_all(b"fake-jpeg").expect("write");
            zip.finish().expect("finish");
        }
        let mut fake = FakeResourceAccess::new();
        fake.insert_file("/lib/comic.cbz", bytes);

        let backend = open_backend_with(&fake, "/lib/comic.cbz", "cbz")
            .expect("open")
            .backend;
        let ReaderBackend::Zip(zip) = backend else {
            panic!("expected zip backend");
        };
        let page = read_zip_page(&zip, 0).expect("page");
        assert_eq!(page, b"fake-jpeg");
    }

    /// 手动样例：`EPUB_ORDER_FIXTURE=/path/to/comic.epub cargo test --lib epub_real_fixture -- --ignored`
    #[test]
    #[ignore = "requires EPUB_ORDER_FIXTURE path to a real comic epub"]
    fn epub_real_fixture_first_pages_follow_spine() {
        let path = std::env::var("EPUB_ORDER_FIXTURE").expect("EPUB_ORDER_FIXTURE");
        let backend = open_backend(&path, "epub").expect("open real epub").backend;
        let ReaderBackend::Epub(epub) = backend else {
            panic!("expected epub");
        };
        let mut archive = epub.archive.lock().expect("lock");
        let spine = collect_epub_spine_image_names(&mut *archive);
        drop(archive);
        assert!(!spine.is_empty());
        assert_eq!(epub.image_entries.len(), spine.len());
        for (page_index, expected_name) in spine.iter().take(12).enumerate() {
            let idx = epub.image_entries[page_index];
            let mut archive = epub.archive.lock().expect("lock");
            let entry = archive.by_index(idx).expect("entry");
            let actual = entry.name().replace('\\', "/");
            assert_eq!(
                actual, *expected_name,
                "page {page_index} should follow spine"
            );
        }
    }

    /// 文件名自然序与 OPF spine 不一致时，阅读页序必须跟随 spine（经 xhtml 内图片）。
    #[test]
    fn epub_page_order_follows_opf_spine_not_filename_sort() {
        let bytes = build_spine_ordered_epub();
        let mut fake = FakeResourceAccess::new();
        fake.insert_file("/lib/comic.epub", bytes);

        let backend = open_backend_with(&fake, "/lib/comic.epub", "epub")
            .expect("open")
            .backend;
        let ReaderBackend::Epub(epub) = backend else {
            panic!("expected epub backend");
        };

        assert_eq!(
            epub.image_entries.len(),
            3,
            "orphan images must not become pages"
        );
        assert_eq!(read_epub_page(&epub, 0).expect("p0"), b"PAGE-C");
        assert_eq!(read_epub_page(&epub, 1).expect("p1"), b"PAGE-A");
        assert_eq!(read_epub_page(&epub, 2).expect("p2"), b"PAGE-B");
    }

    fn build_spine_ordered_epub() -> Vec<u8> {
        let mut bytes = Vec::new();
        {
            let mut zip = ZipWriter::new(Cursor::new(&mut bytes));
            let options = SimpleFileOptions::default();

            zip.start_file("META-INF/container.xml", options)
                .expect("container");
            zip.write_all(
                br#"<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>"#,
            )
            .expect("write container");

            zip.start_file("OEBPS/content.opf", options).expect("opf");
            zip.write_all(
                br#"<?xml version="1.0"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="uid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>spine-order</dc:title>
    <dc:identifier id="uid">spine-order</dc:identifier>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="p1" href="html/page1.xhtml" media-type="application/xhtml+xml"/>
    <item id="p2" href="html/page2.xhtml" media-type="application/xhtml+xml"/>
    <item id="p3" href="html/page3.xhtml" media-type="application/xhtml+xml"/>
    <item id="img_a" href="image/a.png" media-type="image/png"/>
    <item id="img_b" href="image/b.png" media-type="image/png"/>
    <item id="img_c" href="image/c.png" media-type="image/png"/>
    <item id="img_orphan" href="image/00-orphan.png" media-type="image/png"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="p1"/>
    <itemref idref="p2"/>
    <itemref idref="p3"/>
  </spine>
</package>"#,
            )
            .expect("write opf");

            for (name, img) in [
                ("OEBPS/html/page1.xhtml", "image/c.png"),
                ("OEBPS/html/page2.xhtml", "image/a.png"),
                ("OEBPS/html/page3.xhtml", "image/b.png"),
            ] {
                zip.start_file(name, options).expect("xhtml");
                let body = format!(
                    r#"<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
  <body><img src="../{img}"/></body>
</html>"#
                );
                zip.write_all(body.as_bytes()).expect("write xhtml");
            }

            for (name, payload) in [
                ("OEBPS/image/a.png", b"PAGE-A".as_slice()),
                ("OEBPS/image/b.png", b"PAGE-B".as_slice()),
                ("OEBPS/image/c.png", b"PAGE-C".as_slice()),
                ("OEBPS/image/00-orphan.png", b"ORPHAN".as_slice()),
            ] {
                zip.start_file(name, options).expect("img");
                zip.write_all(payload).expect("write img");
            }

            zip.finish().expect("finish");
        }
        bytes
    }
}
