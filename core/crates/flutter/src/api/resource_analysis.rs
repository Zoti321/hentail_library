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
        use hentai_core::resource_analysis::MediaObservationAccessibility::*;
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

fn map_observation(row: hentai_core::resource_analysis::MediaObservationDto) -> MediaObservationDto {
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

pub async fn query_media_observations_frb(
    show_r18: bool,
    library_id: Option<String>,
) -> Result<Vec<MediaObservationDto>, HentaiErrorDto> {
    let rows =
        hentai_core::resource_analysis::query_media_observations(library_id.as_deref(), show_r18)
            .await?;
    Ok(rows.into_iter().map(map_observation).collect())
}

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