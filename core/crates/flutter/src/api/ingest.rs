//! Unclassified archive ingest FRB contracts (ADR-0079 / #682).

use hentai_core::{
    cancel_image_set_ingest as core_cancel, complete_image_set_ingest as core_complete,
    list_image_set_ingest_sessions as core_list, reopen_image_set_ingest as core_reopen,
    retire_image_set_ingest_source as core_retire, run_image_set_ingest as core_run,
    start_image_set_ingest as core_start, ImageSetIngestReportDto as CoreReport,
    ImageSetIngestReportLineDto as CoreReportLine, ImageSetIngestSessionDto as CoreSession,
};

use super::init::HentaiErrorDto;

#[derive(Debug, Clone)]
pub struct ImageSetIngestSessionDto {
    pub session_id: String,
    pub library_id: String,
    pub source_relative_path: String,
    pub target_image_set_id: String,
    pub state: String,
    pub source_retired: bool,
}

impl From<CoreSession> for ImageSetIngestSessionDto {
    fn from(value: CoreSession) -> Self {
        Self {
            session_id: value.session_id,
            library_id: value.library_id,
            source_relative_path: value.source_relative_path,
            target_image_set_id: value.target_image_set_id,
            state: value.state,
            source_retired: value.source_retired,
        }
    }
}

#[derive(Debug, Clone)]
pub struct ImageSetIngestReportLineDto {
    pub name: String,
    pub outcome: String,
    pub image_set_image_id: Option<String>,
}

impl From<CoreReportLine> for ImageSetIngestReportLineDto {
    fn from(value: CoreReportLine) -> Self {
        Self {
            name: value.name,
            outcome: value.outcome,
            image_set_image_id: value.image_set_image_id,
        }
    }
}

#[derive(Debug, Clone)]
pub struct ImageSetIngestReportDto {
    pub session_id: String,
    pub lines: Vec<ImageSetIngestReportLineDto>,
}

impl From<CoreReport> for ImageSetIngestReportDto {
    fn from(value: CoreReport) -> Self {
        Self {
            session_id: value.session_id,
            lines: value
                .lines
                .into_iter()
                .map(ImageSetIngestReportLineDto::from)
                .collect(),
        }
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn start_image_set_ingest_frb(
    library_id: String,
    source_relative_path: String,
    target_image_set_id: Option<String>,
) -> Result<ImageSetIngestSessionDto, HentaiErrorDto> {
    core_start(
        &library_id,
        &source_relative_path,
        target_image_set_id.as_deref(),
    )
    .await
    .map(ImageSetIngestSessionDto::from)
    .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn run_image_set_ingest_frb(
    library_id: String,
    session_id: String,
) -> Result<ImageSetIngestReportDto, HentaiErrorDto> {
    core_run(&library_id, &session_id)
        .await
        .map(ImageSetIngestReportDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn complete_image_set_ingest_frb(
    library_id: String,
    session_id: String,
) -> Result<ImageSetIngestSessionDto, HentaiErrorDto> {
    core_complete(&library_id, &session_id)
        .await
        .map(ImageSetIngestSessionDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn reopen_image_set_ingest_frb(
    library_id: String,
    session_id: String,
) -> Result<ImageSetIngestSessionDto, HentaiErrorDto> {
    core_reopen(&library_id, &session_id)
        .await
        .map(ImageSetIngestSessionDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn list_image_set_ingest_sessions_frb(
    library_id: String,
    state: String,
) -> Result<Vec<ImageSetIngestSessionDto>, HentaiErrorDto> {
    core_list(&library_id, &state)
        .await
        .map(|rows| {
            rows.into_iter()
                .map(ImageSetIngestSessionDto::from)
                .collect()
        })
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn cancel_image_set_ingest_frb(
    library_id: String,
    session_id: String,
) -> Result<ImageSetIngestSessionDto, HentaiErrorDto> {
    core_cancel(&library_id, &session_id)
        .await
        .map(ImageSetIngestSessionDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn retire_image_set_ingest_source_frb(
    library_id: String,
    session_id: String,
    confirm: bool,
) -> Result<ImageSetIngestSessionDto, HentaiErrorDto> {
    core_retire(&library_id, &session_id, confirm)
        .await
        .map(ImageSetIngestSessionDto::from)
        .map_err(HentaiErrorDto::from)
}
