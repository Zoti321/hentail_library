use super::init::HentaiErrorDto;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MediaObservationAccessibilityDto {
    Accessible,
    PathMissing,
    PermissionDenied,
    LibraryRootUnreachable,
}

impl From<hentai_core::resource_analysis::MediaObservationAccessibility>
    for MediaObservationAccessibilityDto
{
    fn from(value: hentai_core::resource_analysis::MediaObservationAccessibility) -> Self {
        use hentai_core::resource_analysis::MediaObservationAccessibility::{
            Accessible, LibraryRootUnreachable, PathMissing, PermissionDenied,
        };
        match value {
            Accessible => Self::Accessible,
            PathMissing => Self::PathMissing,
            PermissionDenied => Self::PermissionDenied,
            LibraryRootUnreachable => Self::LibraryRootUnreachable,
        }
    }
}

#[derive(Debug, Clone)]
pub struct MediaObservationDto {
    pub resource_key: String,
    pub library_id: String,
    pub resource_kind: String,
    pub comic_id: Option<String>,
    pub image_set_id: Option<String>,
    pub accessibility: MediaObservationAccessibilityDto,
    pub observed_modified_ms: Option<i64>,
    pub observed_size: Option<i64>,
    pub catalog_modified_ms: Option<i64>,
    pub catalog_size: Option<i64>,
    pub last_checked_at: i64,
}

#[derive(Debug, Clone)]
pub struct MediaCheckSummaryDto {
    pub library_id: String,
    pub checked_count: i64,
    pub last_checked_at: i64,
}

fn map_observation(
    row: hentai_core::resource_analysis::MediaObservationDto,
) -> MediaObservationDto {
    MediaObservationDto {
        resource_key: row.resource_key,
        library_id: row.library_id,
        resource_kind: row.resource_kind,
        comic_id: row.comic_id,
        image_set_id: row.image_set_id,
        accessibility: row.accessibility.into(),
        observed_modified_ms: row.observed_modified_ms,
        observed_size: row.observed_size,
        catalog_modified_ms: row.catalog_modified_ms,
        catalog_size: row.catalog_size,
        last_checked_at: row.last_checked_at,
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn query_media_observations_frb(
    show_r18: bool,
    library_id: Option<String>,
) -> Result<Vec<MediaObservationDto>, HentaiErrorDto> {
    let rows =
        hentai_core::resource_analysis::query_media_observations(library_id.as_deref(), show_r18)
            .await?;
    Ok(rows.into_iter().map(map_observation).collect())
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn check_library_resources_frb(
    library_id: String,
) -> Result<MediaCheckSummaryDto, HentaiErrorDto> {
    let summary = hentai_core::resource_analysis::check_library_resources(&library_id).await?;
    Ok(MediaCheckSummaryDto {
        library_id: summary.library_id,
        checked_count: summary.checked_count,
        last_checked_at: summary.last_checked_at,
    })
}

#[derive(Debug, Clone)]
pub struct StorageAccountingSummaryDto {
    pub scope_library_id: Option<String>,
    pub catalog_entry_count: i64,
    pub resource_count: i64,
    pub file_count: i64,
    pub image_page_count: i64,
    pub resource_total_size_known: i64,
    pub resource_total_size_unknown_count: i64,
}

#[derive(Debug, Clone)]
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

fn map_storage_summary(
    row: hentai_core::resource_analysis::StorageAccountingSummaryDto,
) -> StorageAccountingSummaryDto {
    StorageAccountingSummaryDto {
        scope_library_id: row.scope_library_id,
        catalog_entry_count: row.catalog_entry_count,
        resource_count: row.resource_count,
        file_count: row.file_count,
        image_page_count: row.image_page_count,
        resource_total_size_known: row.resource_total_size_known,
        resource_total_size_unknown_count: row.resource_total_size_unknown_count,
    }
}

fn map_inventory_row(row: hentai_core::resource_analysis::InventoryRowDto) -> InventoryRowDto {
    InventoryRowDto {
        location_key: row.location_key,
        library_id: row.library_id,
        resource_kind: row.resource_kind,
        resource_type: row.resource_type,
        catalog_entry_ids: row.catalog_entry_ids,
        known_size: row.known_size,
        file_count: row.file_count,
        image_page_count: row.image_page_count,
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn query_storage_accounting_frb(
    show_r18: bool,
    library_id: Option<String>,
) -> Result<StorageAccountingSummaryDto, HentaiErrorDto> {
    let summary =
        hentai_core::resource_analysis::query_storage_accounting(library_id.as_deref(), show_r18)
            .await?;
    Ok(map_storage_summary(summary))
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn query_inventory_frb(
    show_r18: bool,
    library_id: Option<String>,
) -> Result<Vec<InventoryRowDto>, HentaiErrorDto> {
    let rows =
        hentai_core::resource_analysis::query_inventory(library_id.as_deref(), show_r18).await?;
    Ok(rows.into_iter().map(map_inventory_row).collect())
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ReconciliationFindingKindDto {
    Unchecked,
    MissingResource,
    ObservationChanged,
    Inaccessible,
}

impl From<hentai_core::resource_analysis::ReconciliationFindingKind>
    for ReconciliationFindingKindDto
{
    fn from(value: hentai_core::resource_analysis::ReconciliationFindingKind) -> Self {
        use hentai_core::resource_analysis::ReconciliationFindingKind::{
            Inaccessible, MissingResource, ObservationChanged, Unchecked,
        };
        match value {
            Unchecked => Self::Unchecked,
            MissingResource => Self::MissingResource,
            ObservationChanged => Self::ObservationChanged,
            Inaccessible => Self::Inaccessible,
        }
    }
}

#[derive(Debug, Clone)]
pub struct ReconciliationFindingDto {
    pub kind: ReconciliationFindingKindDto,
    pub library_id: String,
    pub resource_key: String,
    pub resource_kind: String,
    pub catalog_entry_id: String,
    pub accessibility: Option<MediaObservationAccessibilityDto>,
    pub catalog_size: Option<i64>,
    pub observed_size: Option<i64>,
    pub catalog_modified_ms: Option<i64>,
    pub observed_modified_ms: Option<i64>,
}

fn map_finding(
    row: hentai_core::resource_analysis::ReconciliationFindingDto,
) -> ReconciliationFindingDto {
    ReconciliationFindingDto {
        kind: row.kind.into(),
        library_id: row.library_id,
        resource_key: row.resource_key,
        resource_kind: row.resource_kind,
        catalog_entry_id: row.catalog_entry_id,
        accessibility: row.accessibility.map(Into::into),
        catalog_size: row.catalog_size,
        observed_size: row.observed_size,
        catalog_modified_ms: row.catalog_modified_ms,
        observed_modified_ms: row.observed_modified_ms,
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn query_reconciliation_findings_frb(
    show_r18: bool,
    library_id: Option<String>,
) -> Result<Vec<ReconciliationFindingDto>, HentaiErrorDto> {
    let rows = hentai_core::resource_analysis::query_reconciliation_findings(
        library_id.as_deref(),
        show_r18,
    )
    .await?;
    Ok(rows.into_iter().map(map_finding).collect())
}

#[derive(Debug, Clone)]
pub struct NeedsMetadataRowDto {
    pub comic_id: String,
    pub library_id: String,
    pub title: String,
}

fn map_needs_metadata_row(
    row: hentai_core::resource_analysis::NeedsMetadataRowDto,
) -> NeedsMetadataRowDto {
    NeedsMetadataRowDto {
        comic_id: row.comic_id,
        library_id: row.library_id,
        title: row.title,
    }
}

/// Read-only Needs metadata work queue; does not write catalog metadata.
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn query_needs_metadata_frb(
    show_r18: bool,
    library_id: Option<String>,
) -> Result<Vec<NeedsMetadataRowDto>, HentaiErrorDto> {
    let rows =
        hentai_core::resource_analysis::query_needs_metadata(library_id.as_deref(), show_r18)
            .await?;
    Ok(rows.into_iter().map(map_needs_metadata_row).collect())
}

#[derive(Debug, Clone)]
pub struct VolumeSpaceDto {
    pub volume_key: String,
    pub mount_path: String,
    pub total_bytes: i64,
    pub available_bytes: i64,
}

/// Local volume capacity for [path]; remote URL roots are rejected.
#[flutter_rust_bridge::frb(sync)]
pub fn query_volume_space_frb(path: String) -> Result<VolumeSpaceDto, HentaiErrorDto> {
    let row = hentai_core::resource_analysis::query_volume_space(&path)?;
    Ok(VolumeSpaceDto {
        volume_key: row.volume_key,
        mount_path: row.mount_path,
        total_bytes: row.total_bytes,
        available_bytes: row.available_bytes,
    })
}
