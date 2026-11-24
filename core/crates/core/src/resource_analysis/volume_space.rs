//! Local volume capacity for Media storage bars (ADR-0070).
//!
//! Reports filesystem total/available for a local path. Remote URL roots are rejected.
//! Catalog Resource total size is not exact disk usage (hard links / sparse).

use std::path::{Path, PathBuf};

use sysinfo::Disks;

use crate::error::HentaiError;

use super::types::VolumeSpaceDto;

/// Query total and available bytes for the volume that contains [path].
///
/// # Errors
/// Returns validation errors for empty/remote paths, or when no matching volume is found.
pub fn query_volume_space(path: &str) -> Result<VolumeSpaceDto, HentaiError> {
    let trimmed = path.trim();
    if trimmed.is_empty() {
        return Err(HentaiError::validation("volume path is empty"));
    }
    if looks_like_remote_url(trimmed) {
        return Err(HentaiError::validation(
            "remote library roots have no local volume capacity",
        ));
    }

    let candidate = PathBuf::from(trimmed);
    let resolved = resolve_existing_ancestor(&candidate);
    let resolved_norm = normalize_for_prefix_match(&resolved);

    let disks = Disks::new_with_refreshed_list();
    let mut best: Option<(usize, &sysinfo::Disk)> = None;
    for disk in disks.list() {
        let mount = normalize_for_prefix_match(disk.mount_point());
        if mount.is_empty() {
            continue;
        }
        if path_has_prefix(&resolved_norm, &mount) {
            let score = mount.len();
            if best.is_none_or(|(best_score, _)| score > best_score) {
                best = Some((score, disk));
            }
        }
    }

    let Some((_, disk)) = best else {
        return Err(HentaiError::validation(format!(
            "no volume found for path: {trimmed}"
        )));
    };

    let mount_display = disk.mount_point().to_string_lossy().replace('\\', "/");
    let volume_key = display_volume_key(&mount_display);

    Ok(VolumeSpaceDto {
        volume_key,
        mount_path: mount_display,
        total_bytes: i64::try_from(disk.total_space()).unwrap_or(i64::MAX),
        available_bytes: i64::try_from(disk.available_space()).unwrap_or(i64::MAX),
    })
}

fn looks_like_remote_url(path: &str) -> bool {
    let lower = path.to_ascii_lowercase();
    lower.starts_with("http://")
        || lower.starts_with("https://")
        || lower.starts_with("webdav://")
        || lower.starts_with("webdavs://")
}

/// Prefer an existing ancestor so Disks prefix match still works when the leaf is missing.
fn resolve_existing_ancestor(path: &Path) -> PathBuf {
    let mut current = path.to_path_buf();
    loop {
        if current.exists() {
            return current;
        }
        match current.parent() {
            Some(parent) if parent != current.as_path() => current = parent.to_path_buf(),
            _ => return path.to_path_buf(),
        }
    }
}

fn normalize_for_prefix_match(path: &Path) -> String {
    let mut s = path.to_string_lossy().replace('\\', "/");
    #[cfg(windows)]
    {
        // Extended path prefix; compare case-insensitively.
        s = s.to_ascii_lowercase();
        if let Some(rest) = s.strip_prefix("//?/") {
            s = rest.to_owned();
        }
    }
    // Trim trailing slash except filesystem root "/".
    // Drive roots become "c:" (not "c:/") so prefix checks stay consistent.
    if s.len() > 1 && s.ends_with('/') {
        s = s[..s.len() - 1].to_owned();
    }
    s
}

fn path_has_prefix(path: &str, mount: &str) -> bool {
    if path == mount {
        return true;
    }
    if mount == "/" {
        return path.starts_with('/');
    }
    // Drive root "c:" matches "c:/..." .
    if mount.len() == 2 && mount.as_bytes()[1] == b':' {
        return path.starts_with(&format!("{mount}/"));
    }
    path.starts_with(mount)
        && (path.len() == mount.len()
            || path.as_bytes().get(mount.len()) == Some(&b'/'))
}

fn display_volume_key(mount_display: &str) -> String {
    let trimmed = mount_display.trim_end_matches('/');
    if trimmed.is_empty() {
        return "/".to_owned();
    }
    // Windows drive root "C:" / "C:/" → "C:"
    if trimmed.len() == 2 && trimmed.as_bytes()[1] == b':' {
        return trimmed.to_ascii_uppercase();
    }
    if let Some((drive, rest)) = trimmed.split_once(':') {
        if drive.len() == 1 && rest.is_empty() {
            return format!("{}:", drive.to_ascii_uppercase());
        }
    }
    trimmed.to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_remote_urls() {
        assert!(query_volume_space("https://nas.example/webdav").is_err());
        assert!(query_volume_space("webdav://host/share").is_err());
    }

    #[test]
    fn rejects_empty() {
        assert!(query_volume_space("").is_err());
        assert!(query_volume_space("   ").is_err());
    }

    #[test]
    fn normalize_unix_prefix_match() {
        let mount = normalize_for_prefix_match(Path::new("/"));
        let path = normalize_for_prefix_match(Path::new("/home/comics"));
        assert!(path_has_prefix(&path, &mount));
    }

    #[cfg(windows)]
    #[test]
    fn normalize_drive_prefix_match() {
        let mount = normalize_for_prefix_match(Path::new(r"C:\"));
        let path = normalize_for_prefix_match(Path::new(r"C:\Comics\Lib"));
        assert!(path_has_prefix(&path, &mount));
    }
}
