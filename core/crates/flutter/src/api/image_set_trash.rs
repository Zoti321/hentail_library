use hentai_core::{
    count_trashed_image_sets, fetch_trashed_image_sets_page, purge_image_sets, restore_image_sets,
    trash_image_sets,
};

use super::comic::PageRequestDto;
use super::init::HentaiErrorDto;

#[derive(Debug, Clone)]
pub struct TrashedImageSetFrbDto {
    pub image_set_id: String,
    pub library_id: String,
    pub relative_path: String,
    pub name: String,
    pub image_count: i32,
    pub created_at: i64,
    pub deleted_at: i64,
    pub library_name: String,
    pub library_kind: String,
}

#[derive(Debug, Clone)]
pub struct PagedTrashedImageSetResultFrbDto {
    pub items: Vec<TrashedImageSetFrbDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

#[derive(Debug, Clone)]
pub struct TrashedImageSetCountsFrbDto {
    pub total: i64,
    pub local: i64,
    pub remote: i64,
}

#[derive(Debug, Clone)]
pub struct ImageSetPurgeResultFrbDto {
    pub succeeded: i32,
    pub failed: i32,
    pub error_samples: Vec<String>,
}

#[flutter_rust_bridge::frb]
pub async fn trash_image_sets_frb(image_set_ids: Vec<String>) -> Result<(), HentaiErrorDto> {
    trash_image_sets(image_set_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn restore_image_sets_frb(image_set_ids: Vec<String>) -> Result<(), HentaiErrorDto> {
    restore_image_sets(image_set_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn purge_image_sets_frb(
    image_set_ids: Vec<String>,
) -> Result<ImageSetPurgeResultFrbDto, HentaiErrorDto> {
    let result = purge_image_sets(image_set_ids)
        .await
        .map_err(HentaiErrorDto::from)?;
    Ok(ImageSetPurgeResultFrbDto {
        succeeded: result.succeeded,
        failed: result.failed,
        error_samples: result.error_samples,
    })
}

#[flutter_rust_bridge::frb]
pub async fn fetch_trashed_image_sets_page_frb(
    request: PageRequestDto,
) -> Result<PagedTrashedImageSetResultFrbDto, HentaiErrorDto> {
    let result = fetch_trashed_image_sets_page(request.into())
        .await
        .map_err(HentaiErrorDto::from)?;
    Ok(PagedTrashedImageSetResultFrbDto {
        items: result
            .items
            .into_iter()
            .map(|item| TrashedImageSetFrbDto {
                image_set_id: item.image_set_id,
                library_id: item.library_id,
                relative_path: item.relative_path,
                name: item.name,
                image_count: item.image_count,
                created_at: item.created_at,
                deleted_at: item.deleted_at,
                library_name: item.library_name,
                library_kind: item.library_kind,
            })
            .collect(),
        total_count: result.total_count,
        page: result.page,
        page_size: result.page_size,
    })
}

#[flutter_rust_bridge::frb]
pub async fn count_trashed_image_sets_frb() -> Result<TrashedImageSetCountsFrbDto, HentaiErrorDto> {
    let counts = count_trashed_image_sets()
        .await
        .map_err(HentaiErrorDto::from)?;
    Ok(TrashedImageSetCountsFrbDto {
        total: counts.total,
        local: counts.local,
        remote: counts.remote,
    })
}
