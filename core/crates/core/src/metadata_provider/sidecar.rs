use std::io::Read;
use std::path::Path;

use crate::error::HentaiError;
use crate::resource::access::{ResourceAccess, ResourceKind};
use crate::resource::ParsedResource;
use crate::resource_metadata::{read_comic_info, MetadataSnapshot};

/// Overlay a valid sidecar snapshot onto a parsed file Resource (ADR-0075).
///
/// Directory Resources keep embedded root ComicInfo; no sidecar consult.
pub(crate) fn apply_sidecar_to_parsed(
    access: &dyn ResourceAccess,
    parsed: &mut ParsedResource,
) -> Result<(), HentaiError> {
    if parsed.resource_type == "dir" {
        return Ok(());
    }
    let Some(snapshot) = read_sidecar_metadata(access, &parsed.path)? else {
        return Ok(());
    };
    overlay_snapshot(parsed, snapshot);
    Ok(())
}

/// Read `{stem}.ComicInfo.xml` beside the Resource. `None` when absent.
/// Err when present but malformed (fail closed).
pub fn read_sidecar_metadata(
    access: &dyn ResourceAccess,
    resource_path: &str,
) -> Result<Option<MetadataSnapshot>, HentaiError> {
    let Some(location) = find_sidecar_location(access, resource_path)? else {
        return Ok(None);
    };
    let mut xml = String::new();
    access
        .open_stream(&location)?
        .read_to_string(&mut xml)
        .map_err(|err| HentaiError::validation(format!("Metadata sidecar read failed: {err}")))?;
    let snapshot = read_comic_info(&xml).map_err(|err| {
        HentaiError::validation(format!("Malformed Metadata sidecar ComicInfo: {err}"))
    })?;
    Ok(Some(snapshot))
}

fn find_sidecar_location(
    access: &dyn ResourceAccess,
    resource_path: &str,
) -> Result<Option<String>, HentaiError> {
    let Some(expected_name) = sidecar_file_name(resource_path) else {
        return Ok(None);
    };
    let Some(parent) = parent_location(resource_path) else {
        return Ok(None);
    };
    let mut matches = Vec::new();
    for entry in access.list(&parent)? {
        if entry.kind == ResourceKind::File && entry.name.eq_ignore_ascii_case(&expected_name) {
            matches.push(entry.location);
        }
    }
    match matches.len() {
        0 => Ok(None),
        1 => Ok(Some(matches.remove(0))),
        _ => Err(HentaiError::validation(
            "Conflicting Metadata sidecar ComicInfo files",
        )),
    }
}

fn sidecar_file_name(resource_path: &str) -> Option<String> {
    let name = Path::new(resource_path).file_name()?.to_str()?;
    let stem = Path::new(name).file_stem()?.to_str()?;
    if stem.is_empty() {
        return None;
    }
    Some(format!("{stem}.ComicInfo.xml"))
}

fn parent_location(location: &str) -> Option<String> {
    let trimmed = location.trim_end_matches(['/', '\\']);
    let idx = trimmed.rfind(['/', '\\'])?;
    if idx == 0 {
        return Some(trimmed[..1].to_owned());
    }
    Some(trimmed[..idx].to_owned())
}

fn overlay_snapshot(parsed: &mut ParsedResource, snapshot: MetadataSnapshot) {
    if !snapshot.title.trim().is_empty() {
        parsed.title.clone_from(&snapshot.title);
    }
    parsed.authors.clone_from(&snapshot.authors);
    parsed.description.clone_from(&snapshot.description);
    parsed.published_at = snapshot.published_at;
    parsed.metadata = Some(snapshot);
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::resource::access::FakeResourceAccess;

    #[test]
    fn finds_case_insensitive_sibling() {
        let mut fake = FakeResourceAccess::new();
        fake.insert_dir("/lib");
        fake.insert_file("/lib/book.cbz", b"zip");
        fake.insert_file(
            "/lib/book.comicinfo.xml",
            br#"<?xml version="1.0"?><ComicInfo><Title>Side</Title></ComicInfo>"#,
        );
        let snap = read_sidecar_metadata(&fake, "/lib/book.cbz")
            .unwrap()
            .expect("sidecar");
        assert_eq!(snap.title, "Side");
    }

    #[test]
    fn absent_sidecar_is_none() {
        let mut fake = FakeResourceAccess::new();
        fake.insert_dir("/lib");
        fake.insert_file("/lib/book.cbz", b"zip");
        assert!(read_sidecar_metadata(&fake, "/lib/book.cbz")
            .unwrap()
            .is_none());
    }

    #[test]
    fn malformed_sidecar_errors() {
        let mut fake = FakeResourceAccess::new();
        fake.insert_dir("/lib");
        fake.insert_file("/lib/book.cbz", b"zip");
        fake.insert_file("/lib/book.ComicInfo.xml", b"nope");
        assert!(read_sidecar_metadata(&fake, "/lib/book.cbz").is_err());
    }
}
