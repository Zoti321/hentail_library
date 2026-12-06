//! Artwork catalog FRB contracts (ADR-0079 / #681).

use hentai_core::{
    build_artwork_read_pages as core_build_artwork_pages,
    build_image_set_read_pages as core_build_set_pages,
    count_trashed_artworks as core_count_trashed, create_artwork as core_create,
    get_artwork_facets as core_get_facets, list_artworks as core_list,
    list_trashed_artwork_entries as core_list_trashed, merge_artworks as core_merge,
    move_artwork_pages as core_move_pages, open_artwork_reader as core_open_artwork_reader,
    purge_artwork_pages as core_purge_pages, purge_artworks as core_purge,
    reorder_artwork_pages as core_reorder_pages, reorder_artworks as core_reorder,
    restore_artwork_pages as core_restore_pages, restore_artworks as core_restore,
    split_artwork as core_split, trash_artwork_pages as core_trash_pages,
    trash_artworks as core_trash, update_artwork_facets as core_update_facets,
    update_artwork_links as core_update_links, update_artwork_title as core_update_title,
    ArtworkDto as CoreArtwork, ArtworkFacetsDto as CoreFacets,
    TrashedArtworkEntry as CoreTrashedEntry, UpdateArtworkFacetsDto as CoreUpdateFacets,
};

use super::image_set::{ImageSetImageDto, ImageSetReaderSessionDto};
use super::init::HentaiErrorDto;

#[derive(Debug, Clone)]
pub struct ArtworkDto {
    pub artwork_id: String,
    pub library_id: String,
    pub image_set_id: String,
    pub title: String,
    pub sort_order: i64,
    pub trashed: bool,
    pub page_image_ids: Vec<String>,
    pub links: Vec<String>,
}

impl From<CoreArtwork> for ArtworkDto {
    fn from(value: CoreArtwork) -> Self {
        Self {
            artwork_id: value.artwork_id,
            library_id: value.library_id,
            image_set_id: value.image_set_id,
            title: value.title,
            sort_order: value.sort_order,
            trashed: value.trashed,
            page_image_ids: value.page_image_ids,
            links: value.links,
        }
    }
}

#[derive(Debug, Clone, Default)]
pub struct ArtworkFacetsDto {
    pub tags: Vec<String>,
    pub parodies: Vec<String>,
    pub characters: Vec<String>,
}

impl From<CoreFacets> for ArtworkFacetsDto {
    fn from(value: CoreFacets) -> Self {
        Self {
            tags: value.tags,
            parodies: value.parodies,
            characters: value.characters,
        }
    }
}

#[derive(Debug, Clone, Default)]
pub struct UpdateArtworkFacetsDto {
    pub tags: Option<Vec<String>>,
    pub parodies: Option<Vec<String>>,
    pub characters: Option<Vec<String>>,
}

impl From<UpdateArtworkFacetsDto> for CoreUpdateFacets {
    fn from(value: UpdateArtworkFacetsDto) -> Self {
        Self {
            tags: value.tags,
            parodies: value.parodies,
            characters: value.characters,
        }
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn list_artworks_frb(
    library_id: String,
    image_set_id: String,
) -> Result<Vec<ArtworkDto>, HentaiErrorDto> {
    core_list(&library_id, &image_set_id)
        .await
        .map(|rows| rows.into_iter().map(ArtworkDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone)]
pub struct TrashedArtworkEntryDto {
    pub artwork_id: String,
    pub title: String,
    pub artwork_trashed: bool,
    pub trashed_page_image_ids: Vec<String>,
}

impl From<CoreTrashedEntry> for TrashedArtworkEntryDto {
    fn from(value: CoreTrashedEntry) -> Self {
        Self {
            artwork_id: value.artwork_id,
            title: value.title,
            artwork_trashed: value.artwork_trashed,
            trashed_page_image_ids: value.trashed_page_image_ids,
        }
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn list_trashed_artwork_entries_frb(
    library_id: String,
    image_set_id: String,
) -> Result<Vec<TrashedArtworkEntryDto>, HentaiErrorDto> {
    core_list_trashed(&library_id, &image_set_id)
        .await
        .map(|rows| rows.into_iter().map(TrashedArtworkEntryDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn count_trashed_artworks_frb(
    library_id: String,
    image_set_id: String,
) -> Result<i64, HentaiErrorDto> {
    core_count_trashed(&library_id, &image_set_id)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn create_artwork_frb(
    library_id: String,
    image_set_id: String,
    page_image_ids: Vec<String>,
    title: Option<String>,
) -> Result<ArtworkDto, HentaiErrorDto> {
    core_create(
        &library_id,
        &image_set_id,
        &page_image_ids,
        title.as_deref(),
    )
    .await
    .map(ArtworkDto::from)
    .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn update_artwork_title_frb(
    library_id: String,
    artwork_id: String,
    title: String,
) -> Result<(), HentaiErrorDto> {
    core_update_title(&library_id, &artwork_id, &title)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn update_artwork_links_frb(
    library_id: String,
    artwork_id: String,
    urls: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_update_links(&library_id, &artwork_id, &urls)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn reorder_artworks_frb(
    library_id: String,
    image_set_id: String,
    ordered_artwork_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_reorder(&library_id, &image_set_id, &ordered_artwork_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn reorder_artwork_pages_frb(
    library_id: String,
    artwork_id: String,
    ordered_page_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_reorder_pages(&library_id, &artwork_id, &ordered_page_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn merge_artworks_frb(
    library_id: String,
    target_artwork_id: String,
    source_artwork_ids: Vec<String>,
) -> Result<ArtworkDto, HentaiErrorDto> {
    core_merge(&library_id, &target_artwork_id, &source_artwork_ids)
        .await
        .map(ArtworkDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn split_artwork_frb(
    library_id: String,
    artwork_id: String,
    page_image_ids: Vec<String>,
    title: Option<String>,
) -> Result<ArtworkDto, HentaiErrorDto> {
    core_split(&library_id, &artwork_id, &page_image_ids, title.as_deref())
        .await
        .map(ArtworkDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn move_artwork_pages_frb(
    library_id: String,
    from_artwork_id: String,
    to_artwork_id: String,
    page_image_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_move_pages(
        &library_id,
        &from_artwork_id,
        &to_artwork_id,
        &page_image_ids,
    )
    .await
    .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn trash_artworks_frb(
    library_id: String,
    artwork_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_trash(&library_id, &artwork_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn restore_artworks_frb(
    library_id: String,
    artwork_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_restore(&library_id, &artwork_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn purge_artworks_frb(
    library_id: String,
    artwork_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_purge(&library_id, &artwork_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn trash_artwork_pages_frb(
    library_id: String,
    artwork_id: String,
    page_image_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_trash_pages(&library_id, &artwork_id, &page_image_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn restore_artwork_pages_frb(
    library_id: String,
    artwork_id: String,
    page_image_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_restore_pages(&library_id, &artwork_id, &page_image_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn purge_artwork_pages_frb(
    library_id: String,
    artwork_id: String,
    page_image_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_purge_pages(&library_id, &artwork_id, &page_image_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn get_artwork_facets_frb(
    library_id: String,
    artwork_id: String,
) -> Result<ArtworkFacetsDto, HentaiErrorDto> {
    core_get_facets(&library_id, &artwork_id)
        .await
        .map(ArtworkFacetsDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn update_artwork_facets_frb(
    library_id: String,
    artwork_id: String,
    patch: UpdateArtworkFacetsDto,
) -> Result<(), HentaiErrorDto> {
    core_update_facets(&library_id, &artwork_id, patch.into())
        .await
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn build_artwork_read_pages_frb(
    library_id: String,
    artwork_id: String,
) -> Result<Vec<ImageSetImageDto>, HentaiErrorDto> {
    core_build_artwork_pages(&library_id, &artwork_id)
        .await
        .map(|rows| rows.into_iter().map(ImageSetImageDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn build_image_set_read_pages_frb(
    library_id: String,
    image_set_id: String,
) -> Result<Vec<ImageSetImageDto>, HentaiErrorDto> {
    core_build_set_pages(&library_id, &image_set_id)
        .await
        .map(|rows| rows.into_iter().map(ImageSetImageDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn open_artwork_reader_frb(
    library_id: String,
    artwork_id: String,
    start_index: i32,
) -> Result<ImageSetReaderSessionDto, HentaiErrorDto> {
    let start = usize::try_from(start_index).map_err(|_| {
        HentaiErrorDto::from(hentai_core::HentaiError::reader_invalid_content(format!(
            "页索引无效: {start_index}"
        )))
    })?;
    core_open_artwork_reader(&library_id, &artwork_id, start)
        .await
        .map(ImageSetReaderSessionDto::from)
        .map_err(HentaiErrorDto::from)
}
