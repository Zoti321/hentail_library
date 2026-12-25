use super::init::HentaiErrorDto;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ComicReadingStatusDto {
    WantToRead,
    Reading,
    Read,
    OnHold,
    Dropped,
}

impl From<ComicReadingStatusDto> for hentai_core::ComicReadingStatus {
    fn from(value: ComicReadingStatusDto) -> Self {
        match value {
            ComicReadingStatusDto::WantToRead => Self::WantToRead,
            ComicReadingStatusDto::Reading => Self::Reading,
            ComicReadingStatusDto::Read => Self::Read,
            ComicReadingStatusDto::OnHold => Self::OnHold,
            ComicReadingStatusDto::Dropped => Self::Dropped,
        }
    }
}

impl From<hentai_core::ComicReadingStatus> for ComicReadingStatusDto {
    fn from(value: hentai_core::ComicReadingStatus) -> Self {
        match value {
            hentai_core::ComicReadingStatus::WantToRead => Self::WantToRead,
            hentai_core::ComicReadingStatus::Reading => Self::Reading,
            hentai_core::ComicReadingStatus::Read => Self::Read,
            hentai_core::ComicReadingStatus::OnHold => Self::OnHold,
            hentai_core::ComicReadingStatus::Dropped => Self::Dropped,
        }
    }
}

#[flutter_rust_bridge::frb]
pub async fn get_comic_reading_status_frb(
    comic_id: String,
) -> Result<Option<ComicReadingStatusDto>, HentaiErrorDto> {
    hentai_core::get_comic_reading_status(&comic_id)
        .await
        .map(|value| value.map(Into::into))
        .map_err(Into::into)
}

#[flutter_rust_bridge::frb]
pub async fn set_comic_reading_status_frb(
    comic_id: String,
    status: Option<ComicReadingStatusDto>,
) -> Result<(), HentaiErrorDto> {
    hentai_core::set_comic_reading_status(&comic_id, status.map(Into::into))
        .await
        .map_err(Into::into)
}
