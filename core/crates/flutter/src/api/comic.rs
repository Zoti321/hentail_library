use hentai_core::{
    self, count_all, fetch_comics_browse_page, fetch_comics_page, find_comic_by_id,
    find_comics_by_ids, init_db, search_by_keyword, search_by_keyword_page,
    search_by_tag_expression_page, ComicGrouping,
};

use super::comic_reading_status::ComicReadingStatusDto;
use super::init::HentaiErrorDto;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ComicGroupingDto {
    None,
    BySeries,
}

impl From<ComicGroupingDto> for ComicGrouping {
    fn from(value: ComicGroupingDto) -> Self {
        match value {
            ComicGroupingDto::None => Self::None,
            ComicGroupingDto::BySeries => Self::BySeries,
        }
    }
}

#[derive(Debug, Clone, Copy)]
pub enum ChipMatchDto {
    Any,
    All,
    Exclude,
    Unassigned,
}

#[derive(Debug, Clone)]
pub struct ChipFilterDto {
    pub catalog_id: i64,
    pub mode: ChipMatchDto,
    pub chip_ids: Vec<i64>,
}

#[derive(Debug, Clone)]
pub struct ChipBrowseDto {
    pub filters: Vec<ChipFilterDto>,
    pub group_catalog_id: Option<i64>,
}

impl From<ChipBrowseDto> for hentai_core::ChipBrowse {
    fn from(value: ChipBrowseDto) -> Self {
        use hentai_core::ChipMatch;
        Self {
            filters: value
                .filters
                .into_iter()
                .map(|f| hentai_core::ChipFilter {
                    catalog_id: f.catalog_id,
                    mode: match f.mode {
                        ChipMatchDto::Any => ChipMatch::Any,
                        ChipMatchDto::All => ChipMatch::All,
                        ChipMatchDto::Exclude => ChipMatch::Exclude,
                        ChipMatchDto::Unassigned => ChipMatch::Unassigned,
                    },
                    chip_ids: f.chip_ids,
                })
                .collect(),
            group_catalog_id: value.group_catalog_id,
        }
    }
}

#[derive(Debug, Clone)]
pub struct ComicFilterDto {
    pub chips: Option<ChipBrowseDto>,
    pub show_r18: bool,
    pub query: Option<String>,
    pub resource_types: Vec<String>,
    pub content_ratings: Vec<String>,
    pub tags_all: Vec<String>,
    pub tags_any: Vec<String>,
    pub tags_exclude: Vec<String>,
    pub authors_all: Vec<String>,
    pub authors_any: Vec<String>,
    pub authors_exclude: Vec<String>,
    pub languages: Vec<String>,
    pub parodies_all: Vec<String>,
    pub parodies_any: Vec<String>,
    pub parodies_exclude: Vec<String>,
    pub characters_all: Vec<String>,
    pub characters_any: Vec<String>,
    pub characters_exclude: Vec<String>,
    pub needs_metadata_only: bool,
    pub reading_status: Option<ComicReadingStatusDto>,
    pub library_id: Option<String>,
}

#[derive(Debug, Clone)]
// This FFI wire shape mirrors independently persisted metadata lock fields.
#[allow(clippy::struct_excessive_bools)]
pub struct ComicMetaLocksDto {
    pub title: bool,
    pub description: bool,
    pub published_at: bool,
    pub content_rating: bool,
    pub authors: bool,
    pub tags: bool,
    pub languages: bool,
    pub parodies: bool,
    pub characters: bool,
}

/// Comic 附着的 Author 引用投影（见 core `ComicAuthorDto`，ADR-0024）。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ComicAuthorDto {
    pub id: Option<i64>,
    pub name: String,
}

#[derive(Debug, Clone)]
pub struct ResourceFingerprintDto {
    pub digest: String,
    pub resource_type: String,
    pub modified_ms: i64,
    pub size: i64,
}

#[derive(Debug, Clone)]
pub struct ComicDto {
    pub comic_id: String,
    pub path: String,
    pub resource_type: String,
    pub resource_size: i64,
    pub resource_fingerprint: Option<ResourceFingerprintDto>,
    pub created_at: i64,
    pub last_updated_at: i64,
    pub title: String,
    pub content_rating: String,
    pub page_count: i32,
    pub description: Option<String>,
    pub published_at: Option<i64>,
    pub last_read_time_ms: Option<i64>,
    pub authors: Vec<ComicAuthorDto>,
    pub tags: Vec<String>,
    pub languages: Vec<String>,
    pub parodies: Vec<String>,
    pub characters: Vec<String>,
    pub locks: ComicMetaLocksDto,
    pub library_id: String,
}

#[derive(Debug, Clone)]
pub struct PageRequestDto {
    pub page: i32,
    pub page_size: i32,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum ComicSortFieldDto {
    #[default]
    Title,
    CreatedAt,
    LastUpdatedAt,
    PublishedAt,
    ReadAt,
    FileSize,
    PageCount,
}

#[derive(Debug, Clone)]
pub struct ComicSortOptionDto {
    pub field: ComicSortFieldDto,
    pub descending: bool,
}

#[derive(Debug, Clone)]
pub struct PagedComicResultDto {
    pub items: Vec<ComicDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

impl From<hentai_core::ComicDto> for ComicDto {
    fn from(value: hentai_core::ComicDto) -> Self {
        Self {
            comic_id: value.comic_id,
            path: value.path,
            resource_type: value.resource_type,
            resource_size: value.resource_size,
            resource_fingerprint: value.resource_fingerprint.map(|fingerprint| {
                ResourceFingerprintDto {
                    digest: fingerprint.digest,
                    resource_type: fingerprint.resource_type,
                    modified_ms: fingerprint.modified_ms,
                    size: fingerprint.size,
                }
            }),
            created_at: value.created_at,
            last_updated_at: value.last_updated_at,
            title: value.title,
            content_rating: value.content_rating,
            page_count: value.page_count,
            description: value.description,
            published_at: value.published_at,
            last_read_time_ms: value.last_read_time_ms,
            authors: value
                .authors
                .into_iter()
                .map(|a| ComicAuthorDto {
                    id: a.id,
                    name: a.name,
                })
                .collect(),
            tags: value.tags,
            languages: value.languages,
            parodies: value.parodies,
            characters: value.characters,
            locks: ComicMetaLocksDto {
                title: value.locks.title,
                description: value.locks.description,
                published_at: value.locks.published_at,
                content_rating: value.locks.content_rating,
                authors: value.locks.authors,
                tags: value.locks.tags,
                languages: value.locks.languages,
                parodies: value.locks.parodies,
                characters: value.locks.characters,
            },
            library_id: value.library_id,
        }
    }
}

impl From<ComicFilterDto> for hentai_core::ComicFilterDto {
    fn from(value: ComicFilterDto) -> Self {
        Self {
            chips: value.chips.map_or_else(Default::default, Into::into),
            show_r18: value.show_r18,
            query: value.query,
            resource_types: value.resource_types,
            content_ratings: value.content_ratings,
            tags_all: value.tags_all,
            tags_any: value.tags_any,
            tags_exclude: value.tags_exclude,
            authors_all: value.authors_all,
            authors_any: value.authors_any,
            authors_exclude: value.authors_exclude,
            languages: value.languages,
            parodies_all: value.parodies_all,
            parodies_any: value.parodies_any,
            parodies_exclude: value.parodies_exclude,
            characters_all: value.characters_all,
            characters_any: value.characters_any,
            characters_exclude: value.characters_exclude,
            needs_metadata_only: value.needs_metadata_only,
            reading_status: value.reading_status.map(Into::into),
            library_id: value.library_id,
        }
    }
}

impl From<PageRequestDto> for hentai_core::PageRequestDto {
    fn from(value: PageRequestDto) -> Self {
        Self {
            page: value.page,
            page_size: value.page_size,
        }
    }
}

impl From<ComicSortOptionDto> for hentai_core::ComicSortOptionDto {
    fn from(value: ComicSortOptionDto) -> Self {
        Self {
            field: match value.field {
                ComicSortFieldDto::Title => hentai_core::ComicSortFieldDto::Title,
                ComicSortFieldDto::CreatedAt => hentai_core::ComicSortFieldDto::CreatedAt,
                ComicSortFieldDto::LastUpdatedAt => hentai_core::ComicSortFieldDto::LastUpdatedAt,
                ComicSortFieldDto::PublishedAt => hentai_core::ComicSortFieldDto::PublishedAt,
                ComicSortFieldDto::ReadAt => hentai_core::ComicSortFieldDto::ReadAt,
                ComicSortFieldDto::FileSize => hentai_core::ComicSortFieldDto::FileSize,
                ComicSortFieldDto::PageCount => hentai_core::ComicSortFieldDto::PageCount,
            },
            descending: value.descending,
        }
    }
}

impl From<hentai_core::PagedComicResultDto> for PagedComicResultDto {
    fn from(value: hentai_core::PagedComicResultDto) -> Self {
        Self {
            items: value.items.into_iter().map(ComicDto::from).collect(),
            total_count: value.total_count,
            page: value.page,
            page_size: value.page_size,
        }
    }
}

/// 库浏览列表瘦 DTO：卡面字段 + 自然序 Tag 名最多 3 个。
#[derive(Debug, Clone)]
pub struct ComicBrowseItemDto {
    pub comic_id: String,
    pub path: String,
    pub title: String,
    pub page_count: i32,
    pub tag_names: Vec<String>,
    pub group_chip_name: Option<String>,
    pub search_snippet: Option<String>,
}

#[derive(Debug, Clone)]
pub struct SearchRelaxSuggestionDto {
    pub kind: String,
    pub label: String,
    pub replacement_query: Option<String>,
}

impl From<hentai_core::SearchRelaxSuggestionDto> for SearchRelaxSuggestionDto {
    fn from(value: hentai_core::SearchRelaxSuggestionDto) -> Self {
        Self {
            kind: value.kind,
            label: value.label,
            replacement_query: value.replacement_query,
        }
    }
}

#[derive(Debug, Clone)]
pub struct PagedComicBrowseResultDto {
    pub items: Vec<ComicBrowseItemDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
    pub suggestions: Vec<SearchRelaxSuggestionDto>,
}

impl From<hentai_core::ComicBrowseItemDto> for ComicBrowseItemDto {
    fn from(value: hentai_core::ComicBrowseItemDto) -> Self {
        Self {
            comic_id: value.comic_id,
            path: value.path,
            title: value.title,
            page_count: value.page_count,
            tag_names: value.tag_names,
            group_chip_name: value.group_chip_name,
            search_snippet: value.search_snippet,
        }
    }
}

impl From<hentai_core::PagedComicBrowseResultDto> for PagedComicBrowseResultDto {
    fn from(value: hentai_core::PagedComicBrowseResultDto) -> Self {
        Self {
            items: value
                .items
                .into_iter()
                .map(ComicBrowseItemDto::from)
                .collect(),
            total_count: value.total_count,
            page: value.page,
            page_size: value.page_size,
            suggestions: value
                .suggestions
                .into_iter()
                .map(SearchRelaxSuggestionDto::from)
                .collect(),
        }
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn init_db_frb(app_data_dir: String, db_file_name: String) -> Result<(), HentaiErrorDto> {
    init_db(&app_data_dir, &db_file_name).map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb(sync)]
pub fn comic_id_from_path_frb(raw_path: String) -> String {
    hentai_core::comic_id_from_path(&raw_path)
}

#[flutter_rust_bridge::frb]
pub async fn fetch_comics_page_frb(
    request: PageRequestDto,
    filter: ComicFilterDto,
    grouping: ComicGroupingDto,
    sort: ComicSortOptionDto,
) -> Result<PagedComicResultDto, HentaiErrorDto> {
    fetch_comics_page(request.into(), filter.into(), grouping.into(), sort.into())
        .await
        .map(PagedComicResultDto::from)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn fetch_comics_browse_page_frb(
    request: PageRequestDto,
    filter: ComicFilterDto,
    grouping: ComicGroupingDto,
    sort: ComicSortOptionDto,
) -> Result<PagedComicBrowseResultDto, HentaiErrorDto> {
    fetch_comics_browse_page(request.into(), filter.into(), grouping.into(), sort.into())
        .await
        .map(PagedComicBrowseResultDto::from)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn find_comic_by_id_frb(comic_id: String) -> Result<Option<ComicDto>, HentaiErrorDto> {
    find_comic_by_id(&comic_id)
        .await
        .map(|opt| opt.map(ComicDto::from))
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn find_comics_by_ids_frb(
    comic_ids: Vec<String>,
) -> Result<Vec<ComicDto>, HentaiErrorDto> {
    find_comics_by_ids(comic_ids)
        .await
        .map(|rows| rows.into_iter().map(ComicDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn search_by_keyword_frb(
    keyword: String,
    library_id: Option<String>,
) -> Result<Vec<ComicDto>, HentaiErrorDto> {
    search_by_keyword(&keyword, library_id)
        .await
        .map(|rows| rows.into_iter().map(ComicDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn search_by_keyword_page_frb(
    keyword: String,
    request: PageRequestDto,
    library_id: Option<String>,
) -> Result<PagedComicResultDto, HentaiErrorDto> {
    search_by_keyword_page(&keyword, request.into(), library_id)
        .await
        .map(PagedComicResultDto::from)
        .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone, Default)]
pub struct UpdateComicUserMetaFrbDto {
    pub title: Option<String>,
    pub content_rating: Option<String>,
    pub description: Option<String>,
    pub published_at: Option<i64>,
    pub authors: Option<Vec<String>>,
    pub tags: Option<Vec<String>>,
    pub languages: Option<Vec<String>>,
    pub parodies: Option<Vec<String>>,
    pub characters: Option<Vec<String>>,
}

#[flutter_rust_bridge::frb(sync)]
pub fn update_comic_user_meta_frb(
    comic_id: String,
    meta: UpdateComicUserMetaFrbDto,
) -> Result<(), HentaiErrorDto> {
    hentai_core::runtime::block_on(hentai_core::update_comic_user_meta(
        &comic_id,
        hentai_core::UpdateComicUserMetaDto {
            title: meta.title,
            content_rating: meta.content_rating,
            description: meta.description,
            published_at: meta.published_at,
            authors: meta.authors,
            tags: meta.tags,
            languages: meta.languages,
            parodies: meta.parodies,
            characters: meta.characters,
        },
    ))
    .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone, Default)]
pub struct SetComicMetaLocksFrbDto {
    pub title: Option<bool>,
    pub description: Option<bool>,
    pub published_at: Option<bool>,
    pub content_rating: Option<bool>,
    pub authors: Option<bool>,
    pub tags: Option<bool>,
    pub languages: Option<bool>,
    pub parodies: Option<bool>,
    pub characters: Option<bool>,
}

#[flutter_rust_bridge::frb(sync)]
pub fn set_comic_meta_locks_frb(
    comic_id: String,
    locks: SetComicMetaLocksFrbDto,
) -> Result<(), HentaiErrorDto> {
    hentai_core::runtime::block_on(hentai_core::set_comic_meta_locks(
        &comic_id,
        hentai_core::SetComicMetaLocksDto {
            title: locks.title,
            description: locks.description,
            published_at: locks.published_at,
            content_rating: locks.content_rating,
            authors: locks.authors,
            tags: locks.tags,
            languages: locks.languages,
            parodies: locks.parodies,
            characters: locks.characters,
        },
    ))
    .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn refresh_comic_metadata_frb(comic_id: String) -> Result<(), HentaiErrorDto> {
    hentai_core::refresh_comic_metadata(&comic_id)
        .await
        .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MultiValueOpFrbDto {
    Add,
    Remove,
    Replace,
}

#[derive(Debug, Clone)]
pub struct MultiValuePatchFrbDto {
    pub op: MultiValueOpFrbDto,
    pub values: Vec<String>,
}

#[derive(Debug, Clone)]
pub enum ScalarPatchFrbDto {
    Replace(String),
    Clear,
}

#[derive(Debug, Clone)]
pub enum PublishedAtPatchFrbDto {
    Replace(i64),
    Clear,
}

#[derive(Debug, Clone, Default)]
pub struct ComicMetadataBulkPatchFrbDto {
    pub tags: Option<MultiValuePatchFrbDto>,
    pub authors: Option<MultiValuePatchFrbDto>,
    pub languages: Option<MultiValuePatchFrbDto>,
    pub parodies: Option<MultiValuePatchFrbDto>,
    pub characters: Option<MultiValuePatchFrbDto>,
    pub content_rating: Option<String>,
    pub description: Option<ScalarPatchFrbDto>,
    pub published_at: Option<PublishedAtPatchFrbDto>,
}

#[derive(Debug, Clone, Default)]
pub struct BulkPatchResultFrbDto {
    pub succeeded: i32,
    pub failed: i32,
    pub unchanged: i32,
    pub cancelled: bool,
    pub error_samples: Vec<String>,
}

fn map_multi_value_op(op: MultiValueOpFrbDto) -> hentai_core::MultiValueOp {
    match op {
        MultiValueOpFrbDto::Add => hentai_core::MultiValueOp::Add,
        MultiValueOpFrbDto::Remove => hentai_core::MultiValueOp::Remove,
        MultiValueOpFrbDto::Replace => hentai_core::MultiValueOp::Replace,
    }
}

fn map_multi_value_patch(patch: MultiValuePatchFrbDto) -> hentai_core::MultiValuePatch {
    hentai_core::MultiValuePatch {
        op: map_multi_value_op(patch.op),
        values: patch.values,
    }
}

fn map_scalar_patch(patch: ScalarPatchFrbDto) -> hentai_core::ScalarPatch {
    match patch {
        ScalarPatchFrbDto::Replace(value) => hentai_core::ScalarPatch::Replace(value),
        ScalarPatchFrbDto::Clear => hentai_core::ScalarPatch::Clear,
    }
}

fn map_published_at_patch(patch: &PublishedAtPatchFrbDto) -> hentai_core::PublishedAtPatch {
    match patch {
        PublishedAtPatchFrbDto::Replace(value) => hentai_core::PublishedAtPatch::Replace(*value),
        PublishedAtPatchFrbDto::Clear => hentai_core::PublishedAtPatch::Clear,
    }
}

fn map_bulk_patch(patch: ComicMetadataBulkPatchFrbDto) -> hentai_core::ComicMetadataBulkPatch {
    hentai_core::ComicMetadataBulkPatch {
        tags: patch.tags.map(map_multi_value_patch),
        authors: patch.authors.map(map_multi_value_patch),
        languages: patch.languages.map(map_multi_value_patch),
        parodies: patch.parodies.map(map_multi_value_patch),
        characters: patch.characters.map(map_multi_value_patch),
        content_rating: patch.content_rating,
        description: patch.description.map(map_scalar_patch),
        published_at: patch.published_at.as_ref().map(map_published_at_patch),
    }
}

#[flutter_rust_bridge::frb]
pub async fn apply_comic_metadata_bulk_patch_frb(
    comic_ids: Vec<String>,
    patch: ComicMetadataBulkPatchFrbDto,
    handle: super::sync::SyncHandleDto,
) -> Result<BulkPatchResultFrbDto, HentaiErrorDto> {
    let result = hentai_core::apply_comic_metadata_bulk_patch(
        comic_ids,
        map_bulk_patch(patch),
        &handle.inner,
    )
    .await
    .map_err(HentaiErrorDto::from)?;
    Ok(BulkPatchResultFrbDto {
        succeeded: result.succeeded,
        failed: result.failed,
        unchanged: result.unchanged,
        cancelled: result.cancelled,
        error_samples: result.error_samples,
    })
}

#[flutter_rust_bridge::frb]
pub async fn search_by_tag_expression_frb(
    must_include: Vec<String>,
    optional_or: Vec<String>,
    must_exclude: Vec<String>,
    library_id: Option<String>,
) -> Result<Vec<ComicDto>, HentaiErrorDto> {
    hentai_core::search_by_tag_expression(must_include, optional_or, must_exclude, library_id)
        .await
        .map(|rows| rows.into_iter().map(ComicDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn search_by_tag_expression_page_frb(
    must_include: Vec<String>,
    optional_or: Vec<String>,
    must_exclude: Vec<String>,
    request: PageRequestDto,
    library_id: Option<String>,
) -> Result<PagedComicResultDto, HentaiErrorDto> {
    search_by_tag_expression_page(
        must_include,
        optional_or,
        must_exclude,
        request.into(),
        library_id,
    )
    .await
    .map(PagedComicResultDto::from)
    .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn count_all_comics_frb() -> Result<i64, HentaiErrorDto> {
    count_all().await.map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn watch_comic_changes(
    sink: crate::frb_generated::StreamSink<i32>,
) -> Result<(), HentaiErrorDto> {
    let mut changes = hentai_core::revision::subscribe();
    while changes.changed().await.is_ok() {
        // Dart 侧只关心「变了」（`watchComicChanges().map((_) {})`），
        // 故推送写路径通知产生的 generation。
        let generation = *changes.borrow_and_update();
        if sink
            .add(hentai_core::util::u64_to_i32(generation & 0x7fff_ffff))
            .is_err()
        {
            break;
        }
    }
    Ok(())
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
    crate::tracing_init::init_tracing_subscriber();
}
