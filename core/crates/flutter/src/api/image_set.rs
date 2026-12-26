use hentai_core::{
    copy_images_into_image_set as core_copy_images,
    delete_image_set_images_on_disk as core_delete_images_on_disk,
    ensure_image_set_cover as core_ensure_cover,
    ensure_image_set_image_thumb as core_ensure_image_thumb,
    fetch_image_sets_page as core_fetch_page, find_image_set_cover as core_find_cover,
    find_image_set_image_thumb as core_find_image_thumb, get_image_set_facets as core_get_facets,
    get_image_set_library_gates as core_get_gates, list_image_set_images as core_list_images,
    list_image_sets as core_list_sets, list_unclassified_resources as core_list_unclassified,
    load_image_set_page_bytes as core_load_image_set_page_bytes,
    open_image_set_reader as core_open_image_set_reader,
    set_image_set_meta_locks as core_set_meta_locks,
    set_image_set_resource_mutation as core_set_resource_mutation,
    summarize_unclassified_resources as core_summarize_unclassified,
    update_image_set_facets as core_update_facets, update_image_set_user_meta as core_update_meta,
    watch_image_set_cover_events as core_watch_cover_events,
    watch_image_set_image_thumb_events as core_watch_image_thumb_events,
    ImageSetCoverDto as CoreCover, ImageSetCoverEvent as CoreCoverEvent,
    ImageSetDto as CoreImageSet, ImageSetFacetsDto as CoreFacets,
    ImageSetImageDto as CoreImageSetImage, ImageSetImageThumbDto as CoreImageThumb,
    ImageSetImageThumbEvent as CoreImageThumbEvent, ImageSetLibraryGatesDto as CoreGates,
    ImageSetReaderSessionDto as CoreImageSetReaderSession, ImageSetSortFieldDto as CoreSortField,
    SetImageSetMetaLocksDto as CoreSetMetaLocks, ThumbnailPriority as CorePriority,
    UnclassifiedResourceDto as CoreUnclassified,
    UnclassifiedResourceSummaryDto as CoreUnclassifiedSummary,
    UpdateImageSetFacetsDto as CoreUpdateFacets, UpdateImageSetUserMetaDto as CoreUpdateMeta,
};

use super::comic::PageRequestDto;
use super::init::HentaiErrorDto;
use super::stream_watch::{emit_or_closed, normalize_watch_result};
use super::thumbnail::ThumbnailPriorityDto;

#[derive(Debug, Clone)]
pub struct ImageSetDto {
    pub image_set_id: String,
    pub library_id: String,
    pub relative_path: String,
    pub name: String,
    pub is_root: bool,
    pub name_locked: bool,
}

#[derive(Debug, Clone)]
pub struct ImageSetImageDto {
    pub image_set_image_id: String,
    pub image_set_id: String,
    pub library_id: String,
    pub carrier_relative_path: String,
    pub member_path: String,
    pub carrier_kind: String,
    pub name: String,
    pub width: Option<u32>,
    pub height: Option<u32>,
}

impl From<CoreImageSet> for ImageSetDto {
    fn from(value: CoreImageSet) -> Self {
        Self {
            image_set_id: value.image_set_id,
            library_id: value.library_id,
            relative_path: value.relative_path,
            name: value.name,
            is_root: value.is_root,
            name_locked: value.name_locked,
        }
    }
}

impl From<CoreImageSetImage> for ImageSetImageDto {
    fn from(value: CoreImageSetImage) -> Self {
        Self {
            image_set_image_id: value.image_set_image_id,
            image_set_id: value.image_set_id,
            library_id: value.library_id,
            carrier_relative_path: value.carrier_relative_path,
            member_path: value.member_path,
            carrier_kind: value.carrier_kind,
            name: value.name,
            width: value.width,
            height: value.height,
        }
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn list_image_sets_frb(library_id: String) -> Result<Vec<ImageSetDto>, HentaiErrorDto> {
    core_list_sets(&library_id)
        .await
        .map(|rows| rows.into_iter().map(ImageSetDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn list_image_set_images_frb(
    library_id: String,
    image_set_id: String,
) -> Result<Vec<ImageSetImageDto>, HentaiErrorDto> {
    core_list_images(&library_id, &image_set_id)
        .await
        .map(|rows| rows.into_iter().map(ImageSetImageDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

/// Persisted Unclassified resource (ADR-0071); management UI deferred.
#[derive(Debug, Clone)]
pub struct UnclassifiedResourceDto {
    pub library_id: String,
    pub relative_path: String,
    pub kind: String,
    pub observed_size: i64,
    pub observed_modified_ms: i64,
    pub image_set_id: Option<String>,
    pub created_at: i64,
}

impl From<CoreUnclassified> for UnclassifiedResourceDto {
    fn from(value: CoreUnclassified) -> Self {
        Self {
            library_id: value.library_id,
            relative_path: value.relative_path,
            kind: value.kind,
            observed_size: value.observed_size,
            observed_modified_ms: value.observed_modified_ms,
            image_set_id: value.image_set_id,
            created_at: value.created_at,
        }
    }
}

/// Unclassified counts for Home / Media composition.
#[derive(Debug, Clone)]
pub struct UnclassifiedResourceSummaryDto {
    pub library_id: String,
    pub total: i64,
    pub root_count: i64,
    pub under_set_count: i64,
}

impl From<CoreUnclassifiedSummary> for UnclassifiedResourceSummaryDto {
    fn from(value: CoreUnclassifiedSummary) -> Self {
        Self {
            library_id: value.library_id,
            total: value.total,
            root_count: value.root_count,
            under_set_count: value.under_set_count,
        }
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn list_unclassified_resources_frb(
    library_id: String,
) -> Result<Vec<UnclassifiedResourceDto>, HentaiErrorDto> {
    core_list_unclassified(&library_id)
        .await
        .map(|rows| {
            rows.into_iter()
                .map(UnclassifiedResourceDto::from)
                .collect()
        })
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn summarize_unclassified_resources_frb(
    library_id: String,
) -> Result<UnclassifiedResourceSummaryDto, HentaiErrorDto> {
    core_summarize_unclassified(&library_id)
        .await
        .map(UnclassifiedResourceSummaryDto::from)
        .map_err(HentaiErrorDto::from)
}

/// Facet bucket: any bound name (case-insensitive) OR, when `unassigned`, no binding.
#[derive(Debug, Clone, Default)]
pub struct ImageSetFacetFilterDto {
    pub any: Vec<String>,
    pub unassigned: bool,
}

/// Catalog query filter for one Image set library; buckets AND-combine.
#[derive(Debug, Clone)]
pub struct ImageSetFilterDto {
    pub chips: Option<super::comic::ChipBrowseDto>,
    pub library_id: String,
    pub authors: ImageSetFacetFilterDto,
    pub tags: ImageSetFacetFilterDto,
    pub parodies: ImageSetFacetFilterDto,
    pub characters: ImageSetFacetFilterDto,
    pub require_images: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum ImageSetSortFieldDto {
    #[default]
    Name,
    ImageCount,
    CreatedAt,
    RelativePath,
}

#[derive(Debug, Clone)]
pub struct ImageSetSortOptionDto {
    pub field: ImageSetSortFieldDto,
    pub descending: bool,
}

/// `ByAuthor` repeats a multi-author set once per matching Author group; unassigned group last.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ImageSetGroupingDto {
    None,
    ByAuthor,
}

#[derive(Debug, Clone)]
pub struct ImageSetAuthorGroupDto {
    pub author_id: i64,
    pub name: String,
}

#[derive(Debug, Clone)]
pub struct ImageSetCatalogItemDto {
    pub image_set: ImageSetDto,
    pub image_count: i64,
    pub created_at: i64,
    pub group_chip_name: Option<String>,
    pub group_author: Option<ImageSetAuthorGroupDto>,
}

#[derive(Debug, Clone)]
pub struct PagedImageSetCatalogDto {
    pub items: Vec<ImageSetCatalogItemDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

impl From<ImageSetFacetFilterDto> for hentai_core::ImageSetFacetFilterDto {
    fn from(value: ImageSetFacetFilterDto) -> Self {
        Self {
            any: value.any,
            unassigned: value.unassigned,
        }
    }
}

impl From<ImageSetFilterDto> for hentai_core::ImageSetFilterDto {
    fn from(value: ImageSetFilterDto) -> Self {
        Self {
            library_id: value.library_id,
            chips: value.chips.map_or_else(Default::default, Into::into),
            authors: value.authors.into(),
            tags: value.tags.into(),
            parodies: value.parodies.into(),
            characters: value.characters.into(),
            require_images: value.require_images,
        }
    }
}

impl From<ImageSetSortOptionDto> for hentai_core::ImageSetSortOptionDto {
    fn from(value: ImageSetSortOptionDto) -> Self {
        Self {
            field: match value.field {
                ImageSetSortFieldDto::Name => CoreSortField::Name,
                ImageSetSortFieldDto::ImageCount => CoreSortField::ImageCount,
                ImageSetSortFieldDto::CreatedAt => CoreSortField::CreatedAt,
                ImageSetSortFieldDto::RelativePath => CoreSortField::RelativePath,
            },
            descending: value.descending,
        }
    }
}

impl From<ImageSetGroupingDto> for hentai_core::ImageSetGroupingDto {
    fn from(value: ImageSetGroupingDto) -> Self {
        match value {
            ImageSetGroupingDto::None => Self::None,
            ImageSetGroupingDto::ByAuthor => Self::ByAuthor,
        }
    }
}

impl From<hentai_core::PagedImageSetCatalogDto> for PagedImageSetCatalogDto {
    fn from(value: hentai_core::PagedImageSetCatalogDto) -> Self {
        Self {
            items: value
                .items
                .into_iter()
                .map(|item| ImageSetCatalogItemDto {
                    image_set: item.image_set.into(),
                    image_count: item.image_count,
                    created_at: item.created_at,
                    group_chip_name: item.group_chip_name,
                    group_author: item.group_author.map(|author| ImageSetAuthorGroupDto {
                        author_id: author.author_id,
                        name: author.name,
                    }),
                })
                .collect(),
            total_count: value.total_count,
            page: value.page,
            page_size: value.page_size,
        }
    }
}

/// One clamped page of the Image set catalog (filter / sort / Author grouping).
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn fetch_image_sets_page_frb(
    request: PageRequestDto,
    filter: ImageSetFilterDto,
    sort: ImageSetSortOptionDto,
    grouping: ImageSetGroupingDto,
) -> Result<PagedImageSetCatalogDto, HentaiErrorDto> {
    core_fetch_page(request.into(), filter.into(), sort.into(), grouping.into())
        .await
        .map(PagedImageSetCatalogDto::from)
        .map_err(HentaiErrorDto::from)
}

/// Writes the user name; a written name is auto-locked.
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn update_image_set_name_frb(
    image_set_id: String,
    name: String,
) -> Result<(), HentaiErrorDto> {
    core_update_meta(&image_set_id, CoreUpdateMeta { name: Some(name) })
        .await
        .map_err(HentaiErrorDto::from)
}

/// Sets the name Metadata field lock only; unlocking does not rescan.
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn set_image_set_name_locked_frb(
    image_set_id: String,
    locked: bool,
) -> Result<(), HentaiErrorDto> {
    core_set_meta_locks(&image_set_id, CoreSetMetaLocks { name: Some(locked) })
        .await
        .map_err(HentaiErrorDto::from)
}

/// Author / Tag / Parody / Character bindings (each name ASC).
#[derive(Debug, Clone)]
pub struct ImageSetFacetsDto {
    pub authors: Vec<String>,
    pub tags: Vec<String>,
    pub parodies: Vec<String>,
    pub characters: Vec<String>,
}

impl From<CoreFacets> for ImageSetFacetsDto {
    fn from(value: CoreFacets) -> Self {
        Self {
            authors: value.authors,
            tags: value.tags,
            parodies: value.parodies,
            characters: value.characters,
        }
    }
}

/// Replace-all Author patch (`None` = leave unchanged, empty = clear). T/P/C are Artwork-owned.
#[derive(Debug, Clone, Default)]
pub struct UpdateImageSetFacetsDto {
    pub authors: Option<Vec<String>>,
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn get_image_set_facets_frb(
    image_set_id: String,
) -> Result<ImageSetFacetsDto, HentaiErrorDto> {
    core_get_facets(&image_set_id)
        .await
        .map(ImageSetFacetsDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn update_image_set_facets_frb(
    image_set_id: String,
    patch: UpdateImageSetFacetsDto,
) -> Result<(), HentaiErrorDto> {
    core_update_facets(
        &image_set_id,
        CoreUpdateFacets {
            authors: patch.authors,
            tags: None,
            parodies: None,
            characters: None,
        },
    )
    .await
    .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone)]
pub struct ImageSetReaderSessionDto {
    pub library_id: String,
    pub image_set_id: String,
    pub pages: Vec<ImageSetImageDto>,
    pub start_index: i32,
}

impl From<CoreImageSetReaderSession> for ImageSetReaderSessionDto {
    fn from(value: CoreImageSetReaderSession) -> Self {
        Self {
            library_id: value.library_id,
            image_set_id: value.image_set_id,
            pages: value
                .pages
                .into_iter()
                .map(ImageSetImageDto::from)
                .collect(),
            start_index: hentai_core::util::usize_to_i32(value.start_index),
        }
    }
}

/// Opens an Image set Read session in catalog order; `start_index` is 0-based.
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn open_image_set_reader_frb(
    library_id: String,
    image_set_id: String,
    start_index: i32,
) -> Result<ImageSetReaderSessionDto, HentaiErrorDto> {
    let start = usize::try_from(start_index).map_err(|_| {
        HentaiErrorDto::from(hentai_core::HentaiError::reader_invalid_content(format!(
            "页索引无效: {start_index}"
        )))
    })?;
    core_open_image_set_reader(&library_id, &image_set_id, start)
        .await
        .map(ImageSetReaderSessionDto::from)
        .map_err(HentaiErrorDto::from)
}

/// Raw bytes of one page; `image` is a page from the opened session.
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn load_image_set_page_bytes_frb(
    library_id: String,
    image: ImageSetImageDto,
) -> Result<Vec<u8>, HentaiErrorDto> {
    let core_image = CoreImageSetImage {
        image_set_image_id: image.image_set_image_id,
        image_set_id: image.image_set_id,
        library_id: image.library_id,
        carrier_relative_path: image.carrier_relative_path,
        member_path: image.member_path,
        carrier_kind: image.carrier_kind,
        name: image.name,
        width: image.width,
        height: image.height,
    };
    core_load_image_set_page_bytes(&library_id, &core_image)
        .await
        .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone)]
pub struct ImageSetCoverDto {
    pub thumbnail: Vec<u8>,
    pub source_image_set_image_id: String,
    pub source_modified_ms: i64,
    pub source_size: i64,
}

impl From<CoreCover> for ImageSetCoverDto {
    fn from(value: CoreCover) -> Self {
        Self {
            thumbnail: value.thumbnail,
            source_image_set_image_id: value.source_image_set_image_id,
            source_modified_ms: value.source_modified_ms,
            source_size: value.source_size,
        }
    }
}

#[derive(Debug, Clone)]
pub enum ImageSetCoverEventDto {
    Ready {
        image_set_id: String,
        thumbnail: Option<Vec<u8>>,
    },
    Progress {
        done: i32,
        total: i32,
        failed: i32,
    },
}

fn map_cover_priority(priority: ThumbnailPriorityDto) -> CorePriority {
    match priority {
        ThumbnailPriorityDto::Critical => CorePriority::Critical,
        ThumbnailPriorityDto::High => CorePriority::High,
        ThumbnailPriorityDto::Low => CorePriority::Low,
    }
}

fn map_cover_event(event: CoreCoverEvent) -> ImageSetCoverEventDto {
    match event {
        CoreCoverEvent::Ready {
            image_set_id,
            thumbnail,
        } => ImageSetCoverEventDto::Ready {
            image_set_id,
            thumbnail,
        },
        CoreCoverEvent::Progress {
            done,
            total,
            failed,
        } => ImageSetCoverEventDto::Progress {
            done,
            total,
            failed,
        },
    }
}

/// Catalog cover JPEG (≤512); `None` when missing / still queued (non-critical).
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn find_image_set_cover_frb(
    image_set_id: String,
) -> Result<Option<ImageSetCoverDto>, HentaiErrorDto> {
    core_find_cover(&image_set_id)
        .await
        .map(|opt| opt.map(ImageSetCoverDto::from))
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn ensure_image_set_cover_frb(
    library_id: String,
    image_set_id: String,
    priority: ThumbnailPriorityDto,
) -> Result<Option<ImageSetCoverDto>, HentaiErrorDto> {
    core_ensure_cover(&library_id, &image_set_id, map_cover_priority(priority))
        .await
        .map(|opt| opt.map(ImageSetCoverDto::from))
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn watch_image_set_cover_events_frb(
    sink: crate::frb_generated::StreamSink<ImageSetCoverEventDto>,
) -> Result<(), HentaiErrorDto> {
    normalize_watch_result(
        core_watch_cover_events(|event| emit_or_closed(&sink, map_cover_event(event))).await,
    )
}

#[derive(Debug, Clone)]
pub struct ImageSetImageThumbDto {
    pub image_set_image_id: String,
    pub thumbnail: Vec<u8>,
    pub source_modified_ms: i64,
    pub source_size: i64,
}

impl From<CoreImageThumb> for ImageSetImageThumbDto {
    fn from(value: CoreImageThumb) -> Self {
        Self {
            image_set_image_id: value.image_set_image_id,
            thumbnail: value.thumbnail,
            source_modified_ms: value.source_modified_ms,
            source_size: value.source_size,
        }
    }
}

/// Detail-grid preview JPEG (≤512); `None` when missing / still queued (non-critical).
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn find_image_set_image_thumb_frb(
    image_set_image_id: String,
) -> Result<Option<ImageSetImageThumbDto>, HentaiErrorDto> {
    core_find_image_thumb(&image_set_image_id)
        .await
        .map(|opt| opt.map(ImageSetImageThumbDto::from))
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn ensure_image_set_image_thumb_frb(
    library_id: String,
    image_set_image_id: String,
    priority: ThumbnailPriorityDto,
) -> Result<Option<ImageSetImageThumbDto>, HentaiErrorDto> {
    core_ensure_image_thumb(
        &library_id,
        &image_set_image_id,
        map_cover_priority(priority),
    )
    .await
    .map(|opt| opt.map(ImageSetImageThumbDto::from))
    .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone)]
pub enum ImageSetImageThumbEventDto {
    Ready {
        image_set_image_id: String,
        thumbnail: Option<Vec<u8>>,
    },
}

fn map_image_thumb_event(event: CoreImageThumbEvent) -> ImageSetImageThumbEventDto {
    match event {
        CoreImageThumbEvent::Ready {
            image_set_image_id,
            thumbnail,
        } => ImageSetImageThumbEventDto::Ready {
            image_set_image_id,
            thumbnail,
        },
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn watch_image_set_image_thumb_events_frb(
    sink: crate::frb_generated::StreamSink<ImageSetImageThumbEventDto>,
) -> Result<(), HentaiErrorDto> {
    normalize_watch_result(
        core_watch_image_thumb_events(|event| emit_or_closed(&sink, map_image_thumb_event(event)))
            .await,
    )
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ImageSetLibraryGatesDto {
    pub resource_mutation: bool,
}

impl From<CoreGates> for ImageSetLibraryGatesDto {
    fn from(value: CoreGates) -> Self {
        Self {
            resource_mutation: value.resource_mutation,
        }
    }
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn get_image_set_library_gates_frb(
    library_id: String,
) -> Result<ImageSetLibraryGatesDto, HentaiErrorDto> {
    core_get_gates(&library_id)
        .await
        .map(ImageSetLibraryGatesDto::from)
        .map_err(HentaiErrorDto::from)
}

/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn set_image_set_resource_mutation_frb(
    library_id: String,
    enabled: bool,
) -> Result<(), HentaiErrorDto> {
    core_set_resource_mutation(&library_id, enabled)
        .await
        .map_err(HentaiErrorDto::from)
}

/// Copy local image files into a directory Image set (requires resource mutation).
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn copy_images_into_image_set_frb(
    library_id: String,
    image_set_id: String,
    source_paths: Vec<String>,
) -> Result<Vec<ImageSetImageDto>, HentaiErrorDto> {
    core_copy_images(&library_id, &image_set_id, &source_paths)
        .await
        .map(|rows| rows.into_iter().map(ImageSetImageDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

/// Delete loose Image set image files on disk and catalog rows (requires resource mutation).
/// # Errors
///
/// Returns an error if validation fails or the requested operation cannot be completed.
pub async fn delete_image_set_images_on_disk_frb(
    library_id: String,
    image_set_id: String,
    image_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_delete_images_on_disk(&library_id, &image_set_id, &image_ids)
        .await
        .map_err(HentaiErrorDto::from)
}
