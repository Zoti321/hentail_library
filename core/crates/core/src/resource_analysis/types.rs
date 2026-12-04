use serde::{Deserialize, Serialize};

use crate::error::HentaiErrorCode;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum MediaObservationAccessibility {
    Accessible,
    PathMissing,
    PermissionDenied,
    LibraryRootUnreachable,
}

impl MediaObservationAccessibility {
    /// Stable wire / DB token for this accessibility class.
    #[must_use]
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Accessible => "accessible",
            Self::PathMissing => "path_missing",
            Self::PermissionDenied => "permission_denied",
            Self::LibraryRootUnreachable => "library_root_unreachable",
        }
    }

    /// Parse a wire / DB token into an accessibility class.
    #[must_use]
    pub fn parse(raw: &str) -> Option<Self> {
        match raw {
            "accessible" => Some(Self::Accessible),
            "path_missing" => Some(Self::PathMissing),
            "permission_denied" => Some(Self::PermissionDenied),
            "library_root_unreachable" => Some(Self::LibraryRootUnreachable),
            _ => None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MediaObservationDto {
    pub resource_key: String,
    pub library_id: String,
    pub resource_kind: String,
    pub comic_id: Option<String>,
    pub image_set_id: Option<String>,
    pub accessibility: MediaObservationAccessibility,
    pub observed_modified_ms: Option<i64>,
    pub observed_size: Option<i64>,
    pub catalog_modified_ms: Option<i64>,
    pub catalog_size: Option<i64>,
    pub last_checked_at: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MediaCheckSummaryDto {
    pub library_id: String,
    pub checked_count: i64,
    pub last_checked_at: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StorageAccountingSummaryDto {
    pub scope_library_id: Option<String>,
    pub catalog_entry_count: i64,
    pub resource_count: i64,
    pub file_count: i64,
    pub image_page_count: i64,
    pub resource_total_size_known: i64,
    pub resource_total_size_unknown_count: i64,
}

/// Local filesystem volume capacity for a library root path.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct VolumeSpaceDto {
    /// Stable group / display key (e.g. `C:` or mount path).
    pub volume_key: String,
    /// Normalized mount path with `/` separators.
    pub mount_path: String,
    pub total_bytes: i64,
    pub available_bytes: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InventoryRowDto {
    pub location_key: String,
    pub library_id: String,
    pub resource_kind: String,
    pub resource_type: String,
    pub catalog_entry_ids: Vec<String>,
    pub known_size: Option<i64>,
    pub file_count: i64,
    pub image_page_count: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ReconciliationFindingKind {
    Unchecked,
    MissingResource,
    ObservationChanged,
    Inaccessible,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReconciliationFindingDto {
    pub kind: ReconciliationFindingKind,
    pub library_id: String,
    pub resource_key: String,
    pub resource_kind: String,
    pub catalog_entry_id: String,
    pub accessibility: Option<MediaObservationAccessibility>,
    pub catalog_size: Option<i64>,
    pub observed_size: Option<i64>,
    pub catalog_modified_ms: Option<i64>,
    pub observed_modified_ms: Option<i64>,
}

/// One Comic in the Needs metadata analysis work queue (read-only).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct NeedsMetadataRowDto {
    pub comic_id: String,
    pub library_id: String,
    pub title: String,
}

pub(crate) struct ObservationUpsert {
    pub resource_key: String,
    pub library_id: String,
    pub resource_kind: String,
    pub accessibility: MediaObservationAccessibility,
    pub observed_modified_ms: Option<i64>,
    pub observed_size: Option<i64>,
    pub catalog_modified_ms: Option<i64>,
    pub catalog_size: Option<i64>,
    pub last_checked_at: i64,
    pub last_error_code: Option<HentaiErrorCode>,
}
