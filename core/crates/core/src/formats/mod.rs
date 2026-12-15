mod pdf;

mod rar;

mod sevenz;

pub use pdf::{
    count_pdf_pages, open_pdf_backend, open_pdf_backend_kept, read_pdf_embedded_meta,
    read_pdf_page, PdfBackend,
};
pub use rar::{
    count_rar_images, open_rar_backend, open_rar_backend_kept, read_rar_cover_bytes, read_rar_page,
    RarBackend,
};
pub(crate) use rar::{list_rar_member_names, read_rar_entry, visit_rar_members};
pub use sevenz::{
    count_sevenz_images, open_sevenz_backend, open_sevenz_backend_kept, read_sevenz_page,
    SevenZBackend,
};
pub(crate) use sevenz::{list_sevenz_member_names, read_sevenz_entry, visit_sevenz_members};

use std::path::Path;

use crate::error::HentaiError;
use crate::resource::{basename, is_comic_image_extension};
use crate::util::natural_sort::compare_filename_natural;

pub(crate) fn is_comic_image_name(name: &str) -> bool {
    let normalized = name.replace('\\', "/");
    let file_name = basename(Path::new(&normalized));
    if file_name.is_empty() {
        return false;
    }
    let ext = Path::new(&file_name)
        .extension()
        .and_then(|e| e.to_str())
        .map_or_default(|e| format!(".{}", e.to_lowercase()));
    is_comic_image_extension(&ext)
}

pub(crate) fn sort_archive_entry_names(mut names: Vec<String>) -> Vec<String> {
    names
        .sort_by(|a, b| compare_filename_natural(&basename(Path::new(a)), &basename(Path::new(b))));
    names
}

pub(crate) fn map_archive_err(context: &str, err: impl std::fmt::Display) -> HentaiError {
    HentaiError::validation(format!("{context}: {err}"))
}

pub(crate) fn map_reader_err(context: &str, err: impl std::fmt::Display) -> HentaiError {
    HentaiError::reader_invalid_content(format!("{context}: {err}"))
}

pub(crate) use rar::read_rar_entry_limited;
pub(crate) use sevenz::read_sevenz_entry_limited;

pub(crate) use pdf::read_pdf_page_limited;
