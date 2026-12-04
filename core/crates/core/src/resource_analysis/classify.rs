use crate::error::{HentaiError, HentaiErrorCode};
use crate::resource::{read_source_stat_with, ResourceAccess, ResourceStat};

use super::types::{MediaObservationAccessibility, ObservationUpsert};

pub(crate) fn accessibility_from_error(error: &HentaiError) -> MediaObservationAccessibility {
    match error.code {
        HentaiErrorCode::ReaderNotFound => MediaObservationAccessibility::PathMissing,
        HentaiErrorCode::PermissionDenied => MediaObservationAccessibility::PermissionDenied,
        HentaiErrorCode::RemoteUnreachable
        | HentaiErrorCode::RemoteAuthFailed
        | HentaiErrorCode::RemoteTlsFailed => MediaObservationAccessibility::LibraryRootUnreachable,
        _ if error.is_remote_access_failure() => {
            MediaObservationAccessibility::LibraryRootUnreachable
        }
        _ => {
            let lower = error.message.to_ascii_lowercase();
            if lower.contains("permission")
                || lower.contains("access denied")
                || lower.contains("拒绝访问")
            {
                MediaObservationAccessibility::PermissionDenied
            } else if lower.contains("不存在") || lower.contains("missing") {
                MediaObservationAccessibility::PathMissing
            } else {
                MediaObservationAccessibility::LibraryRootUnreachable
            }
        }
    }
}

pub(crate) fn probe_root_reachable(
    access: &dyn ResourceAccess,
    root_path: &str,
) -> Result<(), HentaiError> {
    match access.stat(root_path)? {
        None => Err(HentaiError::validation(format!(
            "Library root 不存在: {root_path}"
        ))),
        Some(stat) => {
            if stat.kind == crate::resource::ResourceKind::Dir {
                let _ = access.list(root_path)?;
            }
            Ok(())
        }
    }
}

#[allow(clippy::too_many_arguments)]
pub(crate) fn observe_resource(
    access: &dyn ResourceAccess,
    path: &str,
    resource_type: &str,
    resource_key: &str,
    library_id: &str,
    resource_kind: &str,
    catalog_modified_ms: Option<i64>,
    catalog_size: Option<i64>,
    checked_at: i64,
    root_unreachable: bool,
) -> ObservationUpsert {
    if root_unreachable {
        return ObservationUpsert {
            resource_key: resource_key.to_string(),
            library_id: library_id.to_string(),
            resource_kind: resource_kind.to_string(),
            accessibility: MediaObservationAccessibility::LibraryRootUnreachable,
            observed_modified_ms: None,
            observed_size: None,
            catalog_modified_ms,
            catalog_size,
            last_checked_at: checked_at,
            last_error_code: None,
        };
    }
    let (accessibility, observed_modified_ms, observed_size, last_error_code) =
        match access.stat(path) {
            Err(error) => (
                accessibility_from_error(&error),
                None,
                None,
                Some(error.code),
            ),
            Ok(None) => (MediaObservationAccessibility::PathMissing, None, None, None),
            Ok(Some(ResourceStat {
                modified_ms, size, ..
            })) => {
                let size_i64 = i64::try_from(size).unwrap_or(i64::MAX);
                match read_source_stat_with(access, path, resource_type) {
                    Err(error) => (
                        accessibility_from_error(&error),
                        (modified_ms > 0).then_some(modified_ms),
                        Some(size_i64),
                        Some(error.code),
                    ),
                    Ok(None) => (
                        MediaObservationAccessibility::PathMissing,
                        (modified_ms > 0).then_some(modified_ms),
                        Some(size_i64),
                        None,
                    ),
                    Ok(Some((modified, observed_size))) => (
                        MediaObservationAccessibility::Accessible,
                        (modified > 0).then_some(modified),
                        Some(observed_size),
                        None,
                    ),
                }
            }
        };
    ObservationUpsert {
        resource_key: resource_key.to_string(),
        library_id: library_id.to_string(),
        resource_kind: resource_kind.to_string(),
        accessibility,
        observed_modified_ms,
        observed_size,
        catalog_modified_ms,
        catalog_size,
        last_checked_at: checked_at,
        last_error_code,
    }
}
