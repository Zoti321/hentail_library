//! Resource discovery & parse — Resource → [`ParsedResource`].
//!
//! I/O goes through [access] (filesystem, `WebDAV` or injected streams).
//! Library sync / Metadata refresh consume parse. formats / reader /
//! thumbnail use [media] helpers and [access] (no dependency on sync).

pub mod access;
mod epub;
mod media;
mod parse;
mod stat;

pub use access::{
    local_access, FakeResourceAccess, LocalResourceAccess, ResourceAccess, ResourceEntry,
    ResourceKind, ResourceStat, ResourceStream, WebDavResourceAccess,
};
pub(crate) use epub::collect_epub_spine_image_names;
pub use media::{
    basename, basename_without_extension, can_generate_thumbnail, extension_lower,
    is_comic_image_extension,
};
pub use parse::{
    comic_id_for_path, normalize_roots, parse_directory, parse_directory_with, parse_epub,
    parse_epub_with, parse_file, parse_file_with, parse_pdf, parse_rar_archive,
    parse_resource_with, parse_sevenz_archive, parse_zip_archive, parse_zip_archive_with,
    parsed_to_comic, ParsedResource,
};
pub use stat::{
    read_resource_size, read_resource_size_with, read_source_stat, read_source_stat_with,
};

pub mod page_backend;
mod tail_pages;
pub use tail_pages::{
    resource_source_revision, LocalTailPages, PageReadLimits, ResourcePage, ResourcePageImage,
};
