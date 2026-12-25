use hentai_core::{
    record_reading_activity as core_record_reading_activity,
    refresh_reading_activity_date as core_refresh_reading_activity_date,
    watch_reading_activity_stats as core_watch_reading_activity_stats,
    ReadingActivityStatsDto as CoreReadingActivityStats,
    ReadingDurationSegmentDto as CoreReadingDurationSegment,
};

use super::init::HentaiErrorDto;
use super::stream_watch::{emit_or_closed, normalize_watch_result};

#[derive(Debug, Clone)]
pub struct ReadingActivityStatsDto {
    pub total_duration_ms: i64,
    pub today_duration_ms: i64,
    pub today_date: Option<String>,
    pub upgrade_date: Option<String>,
}

impl From<CoreReadingActivityStats> for ReadingActivityStatsDto {
    fn from(value: CoreReadingActivityStats) -> Self {
        Self {
            total_duration_ms: value.total_duration_ms,
            today_duration_ms: value.today_duration_ms,
            today_date: value.today_date,
            upgrade_date: value.upgrade_date,
        }
    }
}

#[derive(Debug, Clone)]
pub struct ReadingDurationSegmentDto {
    pub local_date: String,
    pub duration_ms: i64,
}

#[flutter_rust_bridge::frb]
pub async fn watch_reading_activity_stats_frb(
    sink: crate::frb_generated::StreamSink<ReadingActivityStatsDto>,
) -> Result<(), HentaiErrorDto> {
    normalize_watch_result(
        core_watch_reading_activity_stats(|stats| {
            emit_or_closed(&sink, ReadingActivityStatsDto::from(stats))
        })
        .await,
    )
}

#[flutter_rust_bridge::frb]
pub async fn record_reading_activity_frb(
    segments: Vec<ReadingDurationSegmentDto>,
    current_date: String,
) -> Result<(), HentaiErrorDto> {
    core_record_reading_activity(
        segments
            .into_iter()
            .map(|segment| CoreReadingDurationSegment {
                local_date: segment.local_date,
                duration_ms: segment.duration_ms,
            })
            .collect(),
        current_date,
    )
    .await
    .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn refresh_reading_activity_date_frb(current_date: String) -> Result<(), HentaiErrorDto> {
    core_refresh_reading_activity_date(current_date)
        .await
        .map_err(HentaiErrorDto::from)
}
