use hentai_core::{
    add_author as core_add, add_author_link as core_add_link,
    apply_author_detail_edit as core_apply_detail_edit, clear_author_image as core_clear_image,
    delete_author_link as core_delete_link, delete_authors_by_names,
    fetch_authors_page_result as core_fetch_page, get_author_detail as core_detail,
    list_all_authors, list_author_links as core_list_links, load_author_image as core_load_image,
    load_author_image_thumbnail as core_load_thumbnail, rename_author as core_rename,
    rename_author_identity, resolve_author_image as core_image, set_author_image as core_set_image,
    update_author_link as core_update_link, watch_authors, AuthorIdentity, AuthorImageRef,
    AuthorImageSlot, AuthorImageSource, AuthorLinkDto, AuthorLinkPlatform,
};

use super::comic::PageRequestDto;
use super::init::HentaiErrorDto;
use super::stream_watch::{emit_or_closed, normalize_watch_result};

#[derive(Debug, Clone)]
pub struct AuthorIdentityFrbDto {
    pub id: i64,
    pub name: String,
    pub verified: bool,
}

impl From<AuthorIdentity> for AuthorIdentityFrbDto {
    fn from(value: AuthorIdentity) -> Self {
        Self {
            id: value.id,
            name: value.name,
            verified: value.verified,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthorLinkPlatformFrb {
    Pixiv,
    X,
    Patreon,
    Fanbox,
    Discord,
    Other,
}

impl From<AuthorLinkPlatform> for AuthorLinkPlatformFrb {
    fn from(value: AuthorLinkPlatform) -> Self {
        match value {
            AuthorLinkPlatform::Pixiv => Self::Pixiv,
            AuthorLinkPlatform::X => Self::X,
            AuthorLinkPlatform::Patreon => Self::Patreon,
            AuthorLinkPlatform::Fanbox => Self::Fanbox,
            AuthorLinkPlatform::Discord => Self::Discord,
            AuthorLinkPlatform::Other => Self::Other,
        }
    }
}

impl From<AuthorLinkPlatformFrb> for AuthorLinkPlatform {
    fn from(value: AuthorLinkPlatformFrb) -> Self {
        match value {
            AuthorLinkPlatformFrb::Pixiv => Self::Pixiv,
            AuthorLinkPlatformFrb::X => Self::X,
            AuthorLinkPlatformFrb::Patreon => Self::Patreon,
            AuthorLinkPlatformFrb::Fanbox => Self::Fanbox,
            AuthorLinkPlatformFrb::Discord => Self::Discord,
            AuthorLinkPlatformFrb::Other => Self::Other,
        }
    }
}

#[derive(Debug, Clone)]
pub struct AuthorLinkFrbDto {
    pub id: i64,
    pub platform: AuthorLinkPlatformFrb,
    pub url: String,
    pub sort_key: i64,
}

impl From<AuthorLinkDto> for AuthorLinkFrbDto {
    fn from(value: AuthorLinkDto) -> Self {
        Self {
            id: value.id,
            platform: value.platform.into(),
            url: value.url,
            sort_key: value.sort_key,
        }
    }
}

#[derive(Debug, Clone)]
pub struct AuthorFacetCountFrbDto {
    pub name: String,
    pub attachment_count: i64,
}

#[derive(Debug, Clone)]
pub struct AuthorTopComicFrbDto {
    pub comic_id: String,
    pub title: String,
}

#[derive(Debug, Clone)]
pub struct AuthorDetailFrbDto {
    pub identity: AuthorIdentityFrbDto,
    pub links: Vec<AuthorLinkFrbDto>,
    pub tags: Vec<AuthorFacetCountFrbDto>,
    pub parodies: Vec<AuthorFacetCountFrbDto>,
    pub characters: Vec<AuthorFacetCountFrbDto>,
    pub top_comics: Vec<AuthorTopComicFrbDto>,
    pub comic_count: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthorImageSourceFrb {
    UserUploaded,
    None,
}

impl From<AuthorImageSource> for AuthorImageSourceFrb {
    fn from(value: AuthorImageSource) -> Self {
        match value {
            AuthorImageSource::UserUploaded => Self::UserUploaded,
            AuthorImageSource::None => Self::None,
        }
    }
}

#[derive(Debug, Clone)]
pub struct AuthorImageRefFrbDto {
    pub avatar_source: AuthorImageSourceFrb,
    pub background_source: AuthorImageSourceFrb,
}

impl From<AuthorImageRef> for AuthorImageRefFrbDto {
    fn from(value: AuthorImageRef) -> Self {
        Self {
            avatar_source: value.avatar_source.into(),
            background_source: value.background_source.into(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct AuthorPagedDto {
    pub items: Vec<AuthorIdentityFrbDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

#[flutter_rust_bridge::frb]
pub async fn list_all_authors_frb() -> Result<Vec<AuthorIdentityFrbDto>, HentaiErrorDto> {
    list_all_authors()
        .await
        .map(|rows| rows.into_iter().map(AuthorIdentityFrbDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn fetch_authors_page_frb(
    request: PageRequestDto,
) -> Result<AuthorPagedDto, HentaiErrorDto> {
    core_fetch_page(request.into())
        .await
        .map(|page| AuthorPagedDto {
            items: page
                .items
                .into_iter()
                .map(AuthorIdentityFrbDto::from)
                .collect(),
            total_count: page.total_count,
            page: page.page,
            page_size: page.page_size,
        })
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn add_author_frb(name: String) -> Result<AuthorIdentityFrbDto, HentaiErrorDto> {
    core_add(&name)
        .await
        .map(AuthorIdentityFrbDto::from)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn delete_authors_by_names_frb(names: Vec<String>) -> Result<(), HentaiErrorDto> {
    delete_authors_by_names(names)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn rename_author_frb(old_name: String, new_name: String) -> Result<(), HentaiErrorDto> {
    core_rename(&old_name, &new_name)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn rename_author_by_id_frb(
    author_id: i64,
    new_name: String,
) -> Result<(), HentaiErrorDto> {
    rename_author_identity(author_id, &new_name)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn watch_authors_frb(
    sink: crate::frb_generated::StreamSink<Vec<AuthorIdentityFrbDto>>,
) -> Result<(), HentaiErrorDto> {
    normalize_watch_result(
        watch_authors(|items| {
            emit_or_closed(
                &sink,
                items.into_iter().map(AuthorIdentityFrbDto::from).collect(),
            )
        })
        .await,
    )
}

#[flutter_rust_bridge::frb]
pub async fn get_author_detail_frb(
    author_id: i64,
    show_r18: bool,
) -> Result<Option<AuthorDetailFrbDto>, HentaiErrorDto> {
    let detail = core_detail(author_id, show_r18)
        .await
        .map_err(HentaiErrorDto::from)?;
    Ok(detail.map(|d| AuthorDetailFrbDto {
        identity: d.identity.into(),
        links: d.links.into_iter().map(AuthorLinkFrbDto::from).collect(),
        tags: d
            .tags
            .into_iter()
            .map(|t| AuthorFacetCountFrbDto {
                name: t.name,
                attachment_count: t.attachment_count,
            })
            .collect(),
        parodies: d
            .parodies
            .into_iter()
            .map(|t| AuthorFacetCountFrbDto {
                name: t.name,
                attachment_count: t.attachment_count,
            })
            .collect(),
        characters: d
            .characters
            .into_iter()
            .map(|t| AuthorFacetCountFrbDto {
                name: t.name,
                attachment_count: t.attachment_count,
            })
            .collect(),
        top_comics: d
            .top_comics
            .into_iter()
            .map(|c| AuthorTopComicFrbDto {
                comic_id: c.comic_id,
                title: c.title,
            })
            .collect(),
        comic_count: d.comic_count,
    }))
}

#[flutter_rust_bridge::frb]
pub async fn list_author_links_frb(
    author_id: i64,
) -> Result<Vec<AuthorLinkFrbDto>, HentaiErrorDto> {
    core_list_links(author_id)
        .await
        .map(|rows| rows.into_iter().map(AuthorLinkFrbDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn add_author_link_frb(
    author_id: i64,
    platform: AuthorLinkPlatformFrb,
    url: String,
) -> Result<AuthorLinkFrbDto, HentaiErrorDto> {
    core_add_link(author_id, platform.into(), &url)
        .await
        .map(AuthorLinkFrbDto::from)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn update_author_link_frb(
    link_id: i64,
    platform: AuthorLinkPlatformFrb,
    url: String,
) -> Result<(), HentaiErrorDto> {
    core_update_link(link_id, platform.into(), &url)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn delete_author_link_frb(author_id: i64, link_id: i64) -> Result<(), HentaiErrorDto> {
    core_delete_link(author_id, link_id)
        .await
        .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone)]
pub struct AuthorLinkInputFrbDto {
    pub platform: AuthorLinkPlatformFrb,
    pub url: String,
}

/// Rename + link delete/add in one Rust transaction (single notify).
#[flutter_rust_bridge::frb]
pub async fn apply_author_detail_edit_frb(
    author_id: i64,
    new_name: Option<String>,
    delete_link_ids: Vec<i64>,
    new_links: Vec<AuthorLinkInputFrbDto>,
) -> Result<(), HentaiErrorDto> {
    let links: Vec<(AuthorLinkPlatform, String)> = new_links
        .into_iter()
        .map(|link| (link.platform.into(), link.url))
        .collect();
    core_apply_detail_edit(
        author_id,
        new_name.as_deref(),
        &delete_link_ids,
        &links,
    )
    .await
    .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn resolve_author_image_frb(
    author_id: i64,
) -> Result<AuthorImageRefFrbDto, HentaiErrorDto> {
    core_image(author_id)
        .await
        .map(AuthorImageRefFrbDto::from)
        .map_err(HentaiErrorDto::from)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthorImageSlotFrb {
    Avatar,
    Background,
}

impl From<AuthorImageSlotFrb> for AuthorImageSlot {
    fn from(value: AuthorImageSlotFrb) -> Self {
        match value {
            AuthorImageSlotFrb::Avatar => Self::Avatar,
            AuthorImageSlotFrb::Background => Self::Background,
        }
    }
}

#[flutter_rust_bridge::frb]
pub async fn set_author_image_frb(
    author_id: i64,
    slot: AuthorImageSlotFrb,
    bytes: Vec<u8>,
) -> Result<(), HentaiErrorDto> {
    core_set_image(author_id, slot.into(), bytes)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn clear_author_image_frb(
    author_id: i64,
    slot: AuthorImageSlotFrb,
) -> Result<(), HentaiErrorDto> {
    core_clear_image(author_id, slot.into())
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn load_author_image_frb(
    author_id: i64,
    slot: AuthorImageSlotFrb,
) -> Result<Option<Vec<u8>>, HentaiErrorDto> {
    tokio::task::spawn_blocking(move || core_load_image(author_id, slot.into()))
        .await
        .map_err(|error| {
            HentaiErrorDto::from(hentai_core::HentaiError::validation(error.to_string()))
        })?
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn load_author_image_thumbnail_frb(
    author_id: i64,
    slot: AuthorImageSlotFrb,
) -> Result<Option<Vec<u8>>, HentaiErrorDto> {
    core_load_thumbnail(author_id, slot.into())
        .await
        .map_err(HentaiErrorDto::from)
}
