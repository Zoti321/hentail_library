//! Shared Library root prefix remapping for Local and Remote (`ADR-0077`).

use std::path::{Path, PathBuf};

use crate::comic_id::normalize_path_for_key;

/// Remap `path` from under `old_root` onto `new_root`, preserving the relative suffix
/// (`old_root` / `new_root` URL or filesystem roots).
///
/// Remote `WebDAV` URL roots use string prefix rules; Local filesystem roots use path strip.
#[must_use]
pub(crate) fn remap_root_relative_path(
    path: &str,
    old_root: &str,
    new_root: &str,
) -> Option<String> {
    let normalized_path = normalize_path_for_key(path);
    let normalized_old_root = normalize_path_for_key(old_root);
    let normalized_new_root = normalize_path_for_key(new_root);
    if normalized_path.is_empty()
        || normalized_old_root.is_empty()
        || normalized_new_root.is_empty()
    {
        return None;
    }
    if is_url_root(&normalized_old_root) || is_url_root(&normalized_path) {
        return remap_url_prefix(&normalized_path, &normalized_old_root, &normalized_new_root);
    }
    let rel = Path::new(&normalized_path)
        .strip_prefix(Path::new(&normalized_old_root))
        .ok()?;
    let mut next = PathBuf::from(new_root.trim());
    if rel != Path::new("") {
        next.push(rel);
    }
    Some(next.to_string_lossy().into_owned())
}

fn is_url_root(value: &str) -> bool {
    let lower = value.to_ascii_lowercase();
    lower.starts_with("http://") || lower.starts_with("https://")
}

fn remap_url_prefix(path: &str, old_root: &str, new_root: &str) -> Option<String> {
    let old = old_root.trim_end_matches('/');
    let path = path.trim_end_matches('/');
    let new = new_root.trim_end_matches('/');
    if path.eq_ignore_ascii_case(old) {
        return Some(new.to_owned());
    }
    let prefix = format!("{old}/");
    let rel = path
        .get(..prefix.len())
        .filter(|head| head.eq_ignore_ascii_case(&prefix))
        .and_then(|_| path.get(prefix.len()..))?;
    if rel.is_empty() {
        Some(new.to_owned())
    } else {
        Some(format!("{new}/{rel}"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn remaps_webdav_url_prefix() {
        assert_eq!(
            remap_root_relative_path(
                "https://nas.example/dav/old/a/book.cbz",
                "https://nas.example/dav/old",
                "https://nas.example/dav/new",
            ),
            Some("https://nas.example/dav/new/a/book.cbz".into())
        );
    }

    #[test]
    fn rejects_paths_outside_old_root() {
        assert!(remap_root_relative_path(
            "https://nas.example/other/book.cbz",
            "https://nas.example/dav/old",
            "https://nas.example/dav/new",
        )
        .is_none());
    }
}
