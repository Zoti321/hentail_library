pub(crate) mod generate;
pub mod hd;
mod queue;

pub use generate::{
    encode_thumbnail_jpeg, generate_thumbnail_jpeg, generate_thumbnail_jpeg_with,
    store_thumbnail_for_comic, store_thumbnail_for_comic_with, thumbnail_needs_generation,
};
pub use queue::{
    enqueue_thumbnails_low, ensure_thumbnail, watch_thumbnail_events, ThumbnailEvent,
    ThumbnailPriority, CRITICAL_WAIT_TIMEOUT,
};

use sea_orm::{DatabaseConnection, TransactionTrait};

use crate::catalog::{use_reader_cover, Target};

use crate::comic::ComicDto;
use crate::error::HentaiError;
use crate::reader::load_page_image_bytes;
use crate::sync::handle::SyncHandle;
use hd::ThumbnailCoverMeta;

pub struct ComicThumbnailDto {
    pub thumbnail: Vec<u8>,
    pub source_modified_ms: i64,
    pub source_size: i64,
    pub is_user_set: bool,
}

pub struct SeriesThumbnailDto {
    pub thumbnail: Vec<u8>,
    pub source_comic_id: String,
    pub source_page_index: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SeriesCoverSource {
    CustomThumbnail { thumbnail: Vec<u8> },
    FallbackComic { comic_id: String },
    Missing,
}

pub struct ThumbnailBatchResult {
    pub failed_count: i32,
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| crate::util::milliseconds_to_i64(d.as_millis()))
}

/// Finds the thumbnail by comic ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_thumbnail_by_comic_id(
    comic_id: &str,
) -> Result<Option<ComicThumbnailDto>, HentaiError> {
    use crate::db::{connection, map_db_err};
    use crate::entity::prelude::*;
    use sea_orm::EntityTrait;
    let db = connection()?;
    if let Some(thumbnail) =
        crate::catalog::cover(&crate::catalog::Target::Comic(comic_id.into())).await?
    {
        return Ok(Some(ComicThumbnailDto {
            thumbnail,
            source_modified_ms: 0,
            source_size: 0,
            is_user_set: true,
        }));
    }
    let row = ComicThumbnails::find_by_id(comic_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(|r| ComicThumbnailDto {
        thumbnail: r.thumbnail,
        source_modified_ms: r.source_modified_ms.unwrap_or(0),
        source_size: r.source_size.unwrap_or(0),
        is_user_set: r.is_user_set,
    }))
}

/// 缩略图的封面来源字段（不读缩略图字节）；无缩略图行时为 `None`。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_thumbnail_cover_meta(
    comic_id: &str,
) -> Result<Option<ThumbnailCoverMeta>, HentaiError> {
    use crate::db::{connection, map_db_err};
    use crate::entity::{comic_thumbnails, prelude::*};
    use sea_orm::{EntityTrait, QuerySelect};
    let db = connection()?;
    let row: Option<(bool, Option<i32>)> = ComicThumbnails::find_by_id(comic_id)
        .select_only()
        .column(comic_thumbnails::Column::IsUserSet)
        .column(comic_thumbnails::Column::SourcePageIndex)
        .into_tuple()
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(
        row.map(|(is_user_set, source_page_index)| ThumbnailCoverMeta {
            is_user_set,
            source_page_index,
        }),
    )
}

/// 将漫画指定页（0-based）编码为缩略图并标记为用户设置封面。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn set_comic_thumbnail_from_page(
    comic_id: &str,
    path: &str,
    resource_type: &str,
    page_index: i32,
) -> Result<(), HentaiError> {
    use crate::db::{connection, map_db_err};
    use crate::entity::{comic_thumbnails, prelude::*};
    use crate::resource::read_source_stat;
    use crate::thumbnail::generate::encode_thumbnail_jpeg;
    use sea_orm::{EntityTrait, Set};
    use std::path::Path;

    let source_bytes = load_page_image_bytes(comic_id, path, resource_type, page_index)?;
    let jpeg = encode_thumbnail_jpeg(&source_bytes)?
        .ok_or_else(|| HentaiError::validation("无法从当前页生成缩略图".to_string()))?;

    let (modified_ms, size) = read_source_stat(Path::new(path), resource_type)?.unwrap_or((0, 0));
    let db = connection()?
        .begin()
        .await
        .map_err(|error| map_db_err(&error))?;
    let active = comic_thumbnails::ActiveModel {
        comic_id: Set(comic_id.to_string()),
        thumbnail: Set(jpeg),
        updated_at: Set(now_ms()),
        source_modified_ms: Set(Some(modified_ms)),
        source_size: Set(Some(size)),
        is_user_set: Set(true),
        source_page_index: Set(Some(page_index)),
    };
    ComicThumbnails::insert(active)
        .on_conflict(
            sea_orm::sea_query::OnConflict::column(comic_thumbnails::Column::ComicId)
                .update_columns([
                    comic_thumbnails::Column::Thumbnail,
                    comic_thumbnails::Column::UpdatedAt,
                    comic_thumbnails::Column::SourceModifiedMs,
                    comic_thumbnails::Column::SourceSize,
                    comic_thumbnails::Column::IsUserSet,
                    comic_thumbnails::Column::SourcePageIndex,
                ])
                .to_owned(),
        )
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    use_reader_cover(&db, &Target::Comic(comic_id.into())).await?;
    db.commit().await.map_err(|error| map_db_err(&error))?;
    crate::revision::notify_committed();
    Ok(())
}

/// 将指定页设为系列自定义封面（每系列仅保留一张）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn set_series_thumbnail_from_page(
    series_id: &str,
    comic_id: &str,
    path: &str,
    resource_type: &str,
    page_index: i32,
) -> Result<(), HentaiError> {
    use crate::db::{connection, map_db_err};
    use crate::entity::{prelude::*, series_thumbnails};
    use crate::thumbnail::generate::encode_thumbnail_jpeg;
    use sea_orm::{EntityTrait, Set};

    let source_bytes = load_page_image_bytes(comic_id, path, resource_type, page_index)?;
    let jpeg = encode_thumbnail_jpeg(&source_bytes)?
        .ok_or_else(|| HentaiError::validation("无法从当前页生成系列缩略图".to_string()))?;

    let db = connection()?
        .begin()
        .await
        .map_err(|error| map_db_err(&error))?;
    let active = series_thumbnails::ActiveModel {
        series_id: Set(series_id.to_string()),
        thumbnail: Set(jpeg),
        updated_at: Set(now_ms()),
        source_comic_id: Set(comic_id.to_string()),
        source_page_index: Set(page_index),
    };
    SeriesThumbnails::insert(active)
        .on_conflict(
            sea_orm::sea_query::OnConflict::column(series_thumbnails::Column::SeriesId)
                .update_columns([
                    series_thumbnails::Column::Thumbnail,
                    series_thumbnails::Column::UpdatedAt,
                    series_thumbnails::Column::SourceComicId,
                    series_thumbnails::Column::SourcePageIndex,
                ])
                .to_owned(),
        )
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    use_reader_cover(&db, &Target::Series(series_id.into())).await?;
    db.commit().await.map_err(|error| map_db_err(&error))?;
    crate::revision::notify_committed();
    Ok(())
}

/// Finds the series thumbnail by series ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_series_thumbnail_by_series_id(
    series_id: &str,
) -> Result<Option<SeriesThumbnailDto>, HentaiError> {
    use crate::db::{connection, map_db_err};
    use crate::entity::prelude::*;
    use sea_orm::EntityTrait;

    let db = connection()?;
    let row = SeriesThumbnails::find_by_id(series_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(|r| SeriesThumbnailDto {
        thumbnail: r.thumbnail,
        source_comic_id: r.source_comic_id,
        source_page_index: r.source_page_index,
    }))
}

/// 系列封面解析：自定义系列缩略图优先，否则回退到 `sort_order` 最大的**可见**成员漫画
///（跳过 Comic trash，ADR-0023）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn resolve_series_cover(series_id: &str) -> Result<SeriesCoverSource, HentaiError> {
    use crate::comic::visibility::visible_comic_id_sql;
    use crate::db::{connection, map_db_err};
    use crate::entity::series_items;
    use sea_orm::sea_query::Expr;
    use sea_orm::{ColumnTrait, EntityTrait, QueryFilter, QueryOrder};

    if let Some(thumbnail) =
        crate::catalog::cover(&crate::catalog::Target::Series(series_id.into())).await?
    {
        return Ok(SeriesCoverSource::CustomThumbnail { thumbnail });
    }
    if let Some(custom) = find_series_thumbnail_by_series_id(series_id).await? {
        return Ok(SeriesCoverSource::CustomThumbnail {
            thumbnail: custom.thumbnail,
        });
    }

    let db = connection()?;
    let items = series_items::Entity::find()
        .filter(series_items::Column::SeriesId.eq(series_id))
        .filter(Expr::cust(visible_comic_id_sql("series_items.comic_id")))
        .order_by_desc(series_items::Column::SortOrder)
        .order_by_asc(series_items::Column::ComicId)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;

    let Some(best) = items.into_iter().next() else {
        return Ok(SeriesCoverSource::Missing);
    };
    Ok(SeriesCoverSource::FallbackComic {
        comic_id: best.comic_id,
    })
}

/// Deletes the thumbnails by comic IDs.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_thumbnails_by_comic_ids(comic_ids: Vec<String>) -> Result<(), HentaiError> {
    use crate::db::{connection, map_db_err};
    use crate::entity::comic_thumbnails;
    use sea_orm::{ColumnTrait, EntityTrait, QueryFilter};
    if comic_ids.is_empty() {
        return Ok(());
    }
    let db = connection()?;
    comic_thumbnails::Entity::delete_many()
        .filter(comic_thumbnails::Column::ComicId.is_in(comic_ids))
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Generates the thumbnails.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn generate_thumbnails(
    db: &DatabaseConnection,
    targets: &[ComicDto],
    handle: &SyncHandle,
    mut on_progress: impl FnMut(i32, i32, Option<String>),
) -> Result<ThumbnailBatchResult, HentaiError> {
    let total = crate::util::usize_to_i32(targets.len());
    let mut done = 0i32;
    let mut failed = 0i32;
    for comic in targets {
        if handle.is_cancelled() {
            break;
        }
        on_progress(done, total, Some(comic.path.clone()));
        match store_thumbnail_for_comic(db, comic).await {
            Ok(Some(_)) => {}
            Ok(None) | Err(_) => failed += 1,
        }
        done += 1;
        on_progress(done, total, Some(comic.path.clone()));
    }
    Ok(ThumbnailBatchResult {
        failed_count: failed,
    })
}

/// Generate an ephemeral preview without creating a catalog or thumbnail row.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn preview_sync_cover(
    library_id: &str,
    comic_id: &str,
    path: &str,
) -> Result<Option<Vec<u8>>, HentaiError> {
    if let Some(cached) = find_thumbnail_by_comic_id(comic_id).await? {
        return Ok(Some(cached.thumbnail));
    }
    let library = crate::library::find_library_by_id(library_id)
        .await?
        .ok_or_else(|| crate::error::HentaiError::validation("库不存在"))?;
    let library_id = library_id.to_owned();
    let path = path.to_owned();
    tokio::task::spawn_blocking(move || {
        use crate::resource::{local_access, ResourceAccess, ResourceKind, WebDavResourceAccess};
        let remote;
        let access: &dyn ResourceAccess = if library.kind == "remote" {
            let password = crate::library::remote_password_for(&library_id).unwrap_or_default();
            remote =
                WebDavResourceAccess::connect(&library.root_path, &library.username, &password)?;
            &remote
        } else {
            let Ok(source) = std::path::Path::new(&path).canonicalize() else {
                return Ok(None);
            };
            let root = std::path::Path::new(&library.root_path)
                .canonicalize()
                .map_err(|error| crate::error::HentaiError::validation(error.to_string()))?;
            if !source.starts_with(root) {
                return Err(crate::error::HentaiError::validation("资源不属于此库"));
            }
            local_access()
        };
        let Some(stat) = access.stat(&path)? else {
            return Ok(None);
        };
        let resource_type = if stat.kind == ResourceKind::Dir {
            "dir".to_owned()
        } else {
            crate::resource::extension_lower(std::path::Path::new(&path))
                .trim_start_matches('.')
                .to_owned()
        };
        crate::thumbnail::generate_thumbnail_jpeg_with(access, &path, &resource_type)
    })
    .await
    .map_err(|error| crate::error::HentaiError::validation(error.to_string()))?
}
