//! Artwork catalog: membership, auto-catalog, list (ADR-0079 / #681).

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::OnceLock;

use regex::Regex;
use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, DatabaseBackend, DatabaseTransaction,
    EntityTrait, PaginatorTrait, QueryFilter, QueryOrder, Set, Statement, TransactionTrait, Value,
};

use url::Url;

use crate::db::{connection, map_db_err};
use crate::entity::{artwork_links, artwork_pages, artworks, image_set_images};
use crate::error::HentaiError;
use crate::library_write::with_library_write;
use crate::util::{millis_now, usize_to_i64};

use super::artwork_facets::{
    delete_artworks_refreshing_cache, merge_artwork_facet_bindings, refresh_image_set_facet_cache,
    snapshot_artwork_facets, write_artwork_facets,
};
use super::ids;
use super::set_access::require_set;

const MAX_ARTWORK_LINKS: usize = 50;

/// Basename without extension matching `^(?<id>\d+)_p(?<page>\d+)-(?<title>.+)$`.
#[derive(Debug, Clone, PartialEq, Eq)]
struct PnMatch {
    group_id: String,
    page: u64,
    title: String,
}

fn pn_regex() -> Option<&'static Regex> {
    static RE: OnceLock<Option<Regex>> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"^(?<id>\d+)_p(?<page>\d+)-(?<title>.+)$").ok())
        .as_ref()
}

fn stem_without_extension(basename: &str) -> &str {
    match basename.rsplit_once('.') {
        Some((stem, ext)) if !stem.is_empty() && !ext.is_empty() && !ext.contains('/') => stem,
        _ => basename,
    }
}

fn parse_pn(basename: &str) -> Option<PnMatch> {
    let stem = stem_without_extension(basename);
    let caps = pn_regex()?.captures(stem)?;
    let group_id = caps.name("id")?.as_str().to_string();
    let page: u64 = caps.name("page")?.as_str().parse().ok()?;
    let title = caps.name("title")?.as_str().to_string();
    if title.is_empty() {
        return None;
    }
    Some(PnMatch {
        group_id,
        page,
        title,
    })
}

fn default_one_to_one_title(basename: &str) -> String {
    stem_without_extension(basename).to_string()
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ArtworkDto {
    pub artwork_id: String,
    pub library_id: String,
    pub image_set_id: String,
    pub title: String,
    pub sort_order: i64,
    pub trashed: bool,
    /// Non-trashed pages in page order (default listing).
    pub page_image_ids: Vec<String>,
    pub links: Vec<String>,
}

/// Default Artwork listing: non–Artwork-trashed; hide when every page is page-trashed.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_artworks(
    library_id: &str,
    image_set_id: &str,
) -> Result<Vec<ArtworkDto>, HentaiError> {
    let db = connection()?;
    require_set(&db, library_id, image_set_id).await?;
    let rows = artworks::Entity::find()
        .filter(artworks::Column::LibraryId.eq(library_id))
        .filter(artworks::Column::ImageSetId.eq(image_set_id))
        .filter(artworks::Column::Trashed.eq(false))
        .order_by_asc(artworks::Column::SortOrder)
        .order_by_asc(artworks::Column::ArtworkId)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut pages = load_set_pages_by_artwork(&db, library_id, image_set_id).await?;
    let mut links = load_set_links_by_artwork(&db, library_id, image_set_id).await?;
    let mut out = Vec::with_capacity(rows.len());
    for row in rows {
        let visible: Vec<String> = pages
            .remove(&row.artwork_id)
            .unwrap_or_default()
            .into_iter()
            .filter(|p| !p.trashed)
            .map(|p| p.image_set_image_id)
            .collect();
        if visible.is_empty() {
            continue;
        }
        let row_links = links.remove(&row.artwork_id).unwrap_or_default();
        out.push(ArtworkDto::from_row(row, visible, row_links));
    }
    Ok(out)
}

/// Artworks of the set that the default listing hides (Artwork-trashed, or every page page-trashed).
/// Derived from [`list_artworks`] so the count and the grid never disagree.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn count_trashed_artworks(
    library_id: &str,
    image_set_id: &str,
) -> Result<i64, HentaiError> {
    let db = connection()?;
    require_set(&db, library_id, image_set_id).await?;
    let total = artworks::Entity::find()
        .filter(artworks::Column::LibraryId.eq(library_id))
        .filter(artworks::Column::ImageSetId.eq(image_set_id))
        .count(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let listed = list_artworks(library_id, image_set_id).await?.len() as u64;
    Ok(i64::try_from(total.saturating_sub(listed)).unwrap_or(i64::MAX))
}

/// Trash area row: one Artwork with something in the trash (ADR-0079 §10).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TrashedArtworkEntry {
    pub artwork_id: String,
    pub title: String,
    /// The Artwork itself is trashed (restore / purge at Artwork level).
    pub artwork_trashed: bool,
    /// Trashed pages of this Artwork: every page when `artwork_trashed`, else page-trashed pages only.
    pub trashed_page_image_ids: Vec<String>,
}

/// Trash area listing for one Image set, in Artwork order; Artworks with nothing trashed are omitted.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_trashed_artwork_entries(
    library_id: &str,
    image_set_id: &str,
) -> Result<Vec<TrashedArtworkEntry>, HentaiError> {
    let db = connection()?;
    require_set(&db, library_id, image_set_id).await?;
    let rows = artworks::Entity::find()
        .filter(artworks::Column::LibraryId.eq(library_id))
        .filter(artworks::Column::ImageSetId.eq(image_set_id))
        .order_by_asc(artworks::Column::SortOrder)
        .order_by_asc(artworks::Column::ArtworkId)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut pages = load_set_pages_by_artwork(&db, library_id, image_set_id).await?;
    let mut out = Vec::new();
    for row in rows {
        let trashed_page_image_ids: Vec<String> = pages
            .remove(&row.artwork_id)
            .unwrap_or_default()
            .into_iter()
            .filter(|p| row.trashed || p.trashed)
            .map(|p| p.image_set_image_id)
            .collect();
        if !row.trashed && trashed_page_image_ids.is_empty() {
            continue;
        }
        out.push(TrashedArtworkEntry {
            artwork_id: row.artwork_id,
            title: row.title,
            artwork_trashed: row.trashed,
            trashed_page_image_ids,
        });
    }
    Ok(out)
}

/// Create Artwork from selected pages (must be non-empty). Pages move from their current Artworks;
/// empty source Artworks are deleted.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn create_artwork(
    library_id: &str,
    image_set_id: &str,
    page_image_ids: &[String],
    title: Option<&str>,
) -> Result<ArtworkDto, HentaiError> {
    if page_image_ids.is_empty() {
        return Err(HentaiError::validation("禁止创建空 Artwork".to_string()));
    }
    let now = millis_now();
    let id = with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        require_set(&txn, library_id, image_set_id).await?;
        validate_pages_in_set(&txn, library_id, image_set_id, page_image_ids).await?;
        reject_trashed_pages(&txn, page_image_ids).await?;
        let resolved_title = resolve_create_title(title, page_image_ids, now);
        let sort_order = next_artwork_sort_order(&txn, image_set_id).await?;
        let seed = format!("create:{now}:{sort_order}");
        let id = ids::artwork_id(library_id, image_set_id, &seed, now);
        let owners: Vec<String> = artwork_pages::Entity::find()
            .filter(artwork_pages::Column::ImageSetImageId.is_in(page_image_ids.to_vec()))
            .all(&txn)
            .await
            .map_err(|e| map_db_err(&e))?
            .into_iter()
            .map(|p| p.artwork_id)
            .collect::<HashSet<_>>()
            .into_iter()
            .collect();
        let facets = snapshot_artwork_facets(&txn, &owners).await?;
        detach_pages(&txn, page_image_ids).await?;
        insert_artwork_with_pages(
            &txn,
            library_id,
            image_set_id,
            &id,
            &resolved_title,
            sort_order,
            &page_image_ids
                .iter()
                .map(String::as_str)
                .collect::<Vec<_>>(),
        )
        .await?;
        write_artwork_facets(&txn, &id, facets).await?;
        refresh_image_set_facet_cache(&txn, image_set_id).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(id)
    })
    .await?;
    list_one_artwork(library_id, &id).await
}

/// Updates the artwork title.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_artwork_title(
    library_id: &str,
    artwork_id: &str,
    title: &str,
) -> Result<(), HentaiError> {
    let title = title.trim();
    if title.is_empty() {
        return Err(HentaiError::validation("Artwork 标题不能为空".to_string()));
    }
    let title = title.to_string();
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let row = require_artwork(&txn, library_id, artwork_id).await?;
        let mut active: artworks::ActiveModel = row.into();
        active.title = Set(title);
        active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Replace-all external links (≤50). URL-format validation only.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_artwork_links(
    library_id: &str,
    artwork_id: &str,
    urls: &[String],
) -> Result<(), HentaiError> {
    if urls.len() > MAX_ARTWORK_LINKS {
        return Err(HentaiError::validation(format!(
            "Artwork 外链最多 {MAX_ARTWORK_LINKS} 条"
        )));
    }
    let validated: Vec<String> = urls
        .iter()
        .map(|u| validate_artwork_url(u))
        .collect::<Result<_, _>>()?;
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_artwork(&txn, library_id, artwork_id).await?;
        artwork_links::Entity::delete_many()
            .filter(artwork_links::Column::ArtworkId.eq(artwork_id))
            .exec(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
        for (sort_order, url) in validated.iter().enumerate() {
            let row = artwork_links::ActiveModel {
                artwork_id: Set(artwork_id.to_string()),
                sort_order: Set(usize_to_i64(sort_order)),
                url: Set(url.clone()),
            };
            row.insert(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Authoritative full-set Artwork reorder.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn reorder_artworks(
    library_id: &str,
    image_set_id: &str,
    ordered_artwork_ids: &[String],
) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        require_set(&txn, library_id, image_set_id).await?;
        let rows = artworks::Entity::find()
            .filter(artworks::Column::LibraryId.eq(library_id))
            .filter(artworks::Column::ImageSetId.eq(image_set_id))
            .all(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
        if ordered_artwork_ids.len() != rows.len() {
            return Err(HentaiError::validation(
                "排序列表必须包含该图集全部 Artwork 且数量一致".to_string(),
            ));
        }
        let known: HashSet<&str> = rows.iter().map(|r| r.artwork_id.as_str()).collect();
        let mut seen = HashSet::new();
        for id in ordered_artwork_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "Artwork 不属于该图集: {id}"
                )));
            }
            if !seen.insert(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "排序列表含重复 Artwork: {id}"
                )));
            }
        }
        let by_id: HashMap<&str, &artworks::Model> =
            rows.iter().map(|r| (r.artwork_id.as_str(), r)).collect();
        for (sort_order, id) in ordered_artwork_ids.iter().enumerate() {
            let row = by_id.get(id.as_str()).ok_or_else(|| missing_member(id))?;
            let mut active: artworks::ActiveModel = (*row).clone().into();
            active.sort_order = Set(usize_to_i64(sort_order));
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Authoritative full membership page reorder.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn reorder_artwork_pages(
    library_id: &str,
    artwork_id: &str,
    ordered_page_ids: &[String],
) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let _ = require_artwork(&txn, library_id, artwork_id).await?;
        let pages = load_pages(&txn, artwork_id).await?;
        if ordered_page_ids.len() != pages.len() {
            return Err(HentaiError::validation(
                "排序列表必须包含该 Artwork 全部页面且数量一致".to_string(),
            ));
        }
        let known: HashSet<&str> = pages
            .iter()
            .map(|p| p.image_set_image_id.as_str())
            .collect();
        let mut seen = HashSet::new();
        for id in ordered_page_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "页面不属于该 Artwork: {id}"
                )));
            }
            if !seen.insert(id.as_str()) {
                return Err(HentaiError::validation(format!("排序列表含重复页面: {id}")));
            }
        }
        let by_id: HashMap<&str, &artwork_pages::Model> = pages
            .iter()
            .map(|p| (p.image_set_image_id.as_str(), p))
            .collect();
        for (sort_order, id) in ordered_page_ids.iter().enumerate() {
            let row = by_id.get(id.as_str()).ok_or_else(|| missing_member(id))?;
            let mut active: artwork_pages::ActiveModel = (*row).clone().into();
            active.sort_order = Set(usize_to_i64(sort_order));
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Append pages from `source_artwork_ids` onto `target_artwork_id`; delete emptied sources.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn merge_artworks(
    library_id: &str,
    target_artwork_id: &str,
    source_artwork_ids: &[String],
) -> Result<ArtworkDto, HentaiError> {
    if source_artwork_ids.is_empty() {
        return Err(HentaiError::validation("合并源不能为空".to_string()));
    }
    if source_artwork_ids.iter().any(|id| id == target_artwork_id) {
        return Err(HentaiError::validation(
            "不能将 Artwork 合并到自身".to_string(),
        ));
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let target = require_artwork(&txn, library_id, target_artwork_id).await?;
        let mut next = load_pages(&txn, target_artwork_id)
            .await?
            .into_iter()
            .map(|p| p.sort_order)
            .max()
            .map_or(0, |m| m.saturating_add(1));
        for source_id in source_artwork_ids {
            let source = require_artwork(&txn, library_id, source_id).await?;
            if source.image_set_id != target.image_set_id {
                return Err(HentaiError::validation(
                    "只能合并同一图集内的 Artwork".to_string(),
                ));
            }
            for page in load_pages(&txn, source_id).await? {
                rebind_page(
                    &txn,
                    source_id,
                    target_artwork_id,
                    &page.image_set_image_id,
                    next,
                )
                .await?;
                next = next.saturating_add(1);
            }
        }
        merge_artwork_facet_bindings(&txn, target_artwork_id, source_artwork_ids).await?;
        delete_artworks_refreshing_cache(&txn, source_artwork_ids).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        list_one_artwork(library_id, target_artwork_id).await
    })
    .await
}

/// Move selected pages out of `artwork_id` into a new Artwork. Source must retain ≥1 page.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn split_artwork(
    library_id: &str,
    artwork_id: &str,
    page_image_ids: &[String],
    title: Option<&str>,
) -> Result<ArtworkDto, HentaiError> {
    if page_image_ids.is_empty() {
        return Err(HentaiError::validation("拆分页面不能为空".to_string()));
    }
    reject_duplicate_pages(page_image_ids)?;
    let now = millis_now();
    let new_id = with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let source = require_artwork(&txn, library_id, artwork_id).await?;
        let pages = load_pages(&txn, artwork_id).await?;
        let known: HashSet<&str> = pages
            .iter()
            .map(|p| p.image_set_image_id.as_str())
            .collect();
        for id in page_image_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "页面不属于该 Artwork: {id}"
                )));
            }
        }
        if page_image_ids.len() >= pages.len() {
            return Err(HentaiError::validation(
                "拆分后源 Artwork 须至少保留一页".to_string(),
            ));
        }
        reject_trashed_pages(&txn, page_image_ids).await?;
        artwork_pages::Entity::delete_many()
            .filter(artwork_pages::Column::ArtworkId.eq(artwork_id))
            .filter(artwork_pages::Column::ImageSetImageId.is_in(page_image_ids.to_vec()))
            .exec(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
        renumber_pages(&txn, artwork_id).await?;
        let resolved_title = resolve_create_title(title, page_image_ids, now);
        let sort_order = next_artwork_sort_order(&txn, &source.image_set_id).await?;
        let seed = format!("split:{now}:{sort_order}");
        let new_id = ids::artwork_id(library_id, &source.image_set_id, &seed, now);
        insert_artwork_with_pages(
            &txn,
            library_id,
            &source.image_set_id,
            &new_id,
            &resolved_title,
            sort_order,
            &page_image_ids
                .iter()
                .map(String::as_str)
                .collect::<Vec<_>>(),
        )
        .await?;
        merge_artwork_facet_bindings(&txn, &new_id, &[artwork_id.to_string()]).await?;
        refresh_image_set_facet_cache(&txn, &source.image_set_id).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(new_id)
    })
    .await?;
    list_one_artwork(library_id, &new_id).await
}

/// Move pages to `to_artwork_id`. If the source empties, delete it. Pages cannot be removed
/// without a target; use [`split_artwork`] to detach pages into a new Artwork.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn move_artwork_pages(
    library_id: &str,
    from_artwork_id: &str,
    to_artwork_id: &str,
    page_image_ids: &[String],
) -> Result<(), HentaiError> {
    if page_image_ids.is_empty() {
        return Ok(());
    }
    if from_artwork_id == to_artwork_id {
        return Err(HentaiError::validation("源与目标 Artwork 相同".to_string()));
    }
    reject_duplicate_pages(page_image_ids)?;
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let from = require_artwork(&txn, library_id, from_artwork_id).await?;
        let to = require_artwork(&txn, library_id, to_artwork_id).await?;
        if from.image_set_id != to.image_set_id {
            return Err(HentaiError::validation(
                "只能在同一图集内移动页面".to_string(),
            ));
        }
        let from_pages = load_pages(&txn, from_artwork_id).await?;
        let known: HashSet<&str> = from_pages
            .iter()
            .map(|p| p.image_set_image_id.as_str())
            .collect();
        for id in page_image_ids {
            if !known.contains(id.as_str()) {
                return Err(HentaiError::validation(format!(
                    "页面不属于源 Artwork: {id}"
                )));
            }
        }
        let mut next = load_pages(&txn, to_artwork_id)
            .await?
            .into_iter()
            .map(|p| p.sort_order)
            .max()
            .map_or(0, |m| m.saturating_add(1));
        for id in page_image_ids {
            rebind_page(&txn, from_artwork_id, to_artwork_id, id, next).await?;
            next = next.saturating_add(1);
        }
        let remaining = load_pages(&txn, from_artwork_id).await?;
        if remaining.is_empty() {
            merge_artwork_facet_bindings(&txn, to_artwork_id, &[from_artwork_id.to_string()])
                .await?;
            delete_artworks_refreshing_cache(&txn, &[from_artwork_id.to_string()]).await?;
        } else {
            renumber_pages(&txn, from_artwork_id).await?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

async fn list_one_artwork(library_id: &str, artwork_id: &str) -> Result<ArtworkDto, HentaiError> {
    let db = connection()?;
    let row = require_artwork(&db, library_id, artwork_id).await?;
    let visible = load_pages(&db, artwork_id)
        .await?
        .into_iter()
        .filter(|p| !p.trashed)
        .map(|p| p.image_set_image_id)
        .collect();
    let links = load_links(&db, artwork_id).await?;
    Ok(ArtworkDto::from_row(row, visible, links))
}

impl ArtworkDto {
    fn from_row(row: artworks::Model, page_image_ids: Vec<String>, links: Vec<String>) -> Self {
        Self {
            artwork_id: row.artwork_id,
            library_id: row.library_id,
            image_set_id: row.image_set_id,
            title: row.title,
            sort_order: row.sort_order,
            trashed: row.trashed,
            page_image_ids,
            links,
        }
    }
}

fn validate_artwork_url(url: &str) -> Result<String, HentaiError> {
    let trimmed = url.trim().to_string();
    if trimmed.is_empty() {
        return Err(HentaiError::validation("链接不能为空".to_string()));
    }
    let lower = trimmed.to_ascii_lowercase();
    if !(lower.starts_with("http://") || lower.starts_with("https://")) {
        return Err(HentaiError::validation(
            "链接必须以 http:// 或 https:// 开头".to_string(),
        ));
    }
    let parsed =
        Url::parse(&trimmed).map_err(|_| HentaiError::validation("链接格式无效".to_string()))?;
    if parsed.host_str().unwrap_or("").is_empty() {
        return Err(HentaiError::validation("链接主机无效".to_string()));
    }
    Ok(trimmed)
}

fn resolve_create_title(title: Option<&str>, page_ids: &[String], now: i64) -> String {
    title
        .map(str::trim)
        .filter(|t| !t.is_empty())
        .map_or_else(|| format!("作品-{now}-{}", page_ids.len()), str::to_string)
}

pub(super) async fn require_artwork<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    artwork_id: &str,
) -> Result<artworks::Model, HentaiError> {
    let row = artworks::Entity::find_by_id(artwork_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation(format!("Artwork 不存在: {artwork_id}")))?;
    if row.library_id != library_id {
        return Err(HentaiError::validation(
            "Artwork 不属于该图集库".to_string(),
        ));
    }
    Ok(row)
}

/// Re-parents one page row; trash state and timestamps travel with it.
async fn rebind_page(
    txn: &DatabaseTransaction,
    from: &str,
    to: &str,
    image_set_image_id: &str,
    sort_order: i64,
) -> Result<(), HentaiError> {
    txn.execute(Statement::from_sql_and_values(
        DatabaseBackend::Sqlite,
        "UPDATE artwork_pages SET artwork_id = ?, sort_order = ? WHERE artwork_id = ? AND image_set_image_id = ?",
        [
            text_value(to),
            Value::BigInt(Some(sort_order)),
            text_value(from),
            text_value(image_set_image_id),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

pub(super) fn text_value(v: &str) -> Value {
    Value::String(Some(Box::new(v.to_string())))
}

/// Pages of every Artwork in one Image set, grouped by Artwork (one query).
async fn load_set_pages_by_artwork<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    image_set_id: &str,
) -> Result<HashMap<String, Vec<artwork_pages::Model>>, HentaiError> {
    let rows = artwork_pages::Entity::find()
        .from_raw_sql(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            "SELECT p.* FROM artwork_pages p JOIN artworks a ON a.artwork_id = p.artwork_id              WHERE a.library_id = ? AND a.image_set_id = ?              ORDER BY p.artwork_id, p.sort_order, p.image_set_image_id",
            [text_value(library_id), text_value(image_set_id)],
        ))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut by_artwork: HashMap<String, Vec<artwork_pages::Model>> = HashMap::new();
    for row in rows {
        by_artwork
            .entry(row.artwork_id.clone())
            .or_default()
            .push(row);
    }
    Ok(by_artwork)
}

/// External links of every Artwork in one Image set, grouped by Artwork (one query).
async fn load_set_links_by_artwork<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    image_set_id: &str,
) -> Result<HashMap<String, Vec<String>>, HentaiError> {
    let rows = artwork_links::Entity::find()
        .from_raw_sql(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            "SELECT l.* FROM artwork_links l JOIN artworks a ON a.artwork_id = l.artwork_id              WHERE a.library_id = ? AND a.image_set_id = ?              ORDER BY l.artwork_id, l.sort_order",
            [text_value(library_id), text_value(image_set_id)],
        ))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut by_artwork: HashMap<String, Vec<String>> = HashMap::new();
    for row in rows {
        by_artwork.entry(row.artwork_id).or_default().push(row.url);
    }
    Ok(by_artwork)
}

pub(super) async fn load_pages<C: ConnectionTrait>(
    db: &C,
    artwork_id: &str,
) -> Result<Vec<artwork_pages::Model>, HentaiError> {
    artwork_pages::Entity::find()
        .filter(artwork_pages::Column::ArtworkId.eq(artwork_id))
        .order_by_asc(artwork_pages::Column::SortOrder)
        .order_by_asc(artwork_pages::Column::ImageSetImageId)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))
}

async fn load_links<C: ConnectionTrait>(
    db: &C,
    artwork_id: &str,
) -> Result<Vec<String>, HentaiError> {
    Ok(artwork_links::Entity::find()
        .filter(artwork_links::Column::ArtworkId.eq(artwork_id))
        .order_by_asc(artwork_links::Column::SortOrder)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .into_iter()
        .map(|r| r.url)
        .collect())
}

async fn validate_pages_in_set<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    image_set_id: &str,
    page_ids: &[String],
) -> Result<(), HentaiError> {
    let rows = image_set_images::Entity::find()
        .filter(image_set_images::Column::LibraryId.eq(library_id))
        .filter(image_set_images::Column::ImageSetId.eq(image_set_id))
        .filter(image_set_images::Column::ImageSetImageId.is_in(page_ids.to_vec()))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let known: HashSet<&str> = rows.iter().map(|r| r.image_set_image_id.as_str()).collect();
    let mut seen = HashSet::new();
    for id in page_ids {
        if !known.contains(id.as_str()) {
            return Err(HentaiError::validation(format!(
                "图集图片不属于该图集: {id}"
            )));
        }
        if !seen.insert(id.as_str()) {
            return Err(HentaiError::validation(format!("页面重复: {id}")));
        }
    }
    Ok(())
}

fn missing_member(id: &str) -> HentaiError {
    HentaiError::validation(format!("列表与数据不一致: {id}"))
}

fn reject_duplicate_pages(page_ids: &[String]) -> Result<(), HentaiError> {
    let mut seen = HashSet::new();
    match page_ids.iter().find(|id| !seen.insert(id.as_str())) {
        Some(id) => Err(HentaiError::validation(format!("页面重复: {id}"))),
        None => Ok(()),
    }
}

/// Trashed pages must be restored before they can join a new Artwork (never silently revived).
async fn reject_trashed_pages<C: ConnectionTrait>(
    db: &C,
    page_ids: &[String],
) -> Result<(), HentaiError> {
    let trashed = artwork_pages::Entity::find()
        .filter(artwork_pages::Column::ImageSetImageId.is_in(page_ids.to_vec()))
        .filter(artwork_pages::Column::Trashed.eq(true))
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    match trashed {
        Some(page) => Err(HentaiError::validation(format!(
            "回收站页面须先恢复才能加入 Artwork: {}",
            page.image_set_image_id
        ))),
        None => Ok(()),
    }
}

/// Detach pages from current Artworks; delete Artworks left empty.
async fn detach_pages(txn: &DatabaseTransaction, page_ids: &[String]) -> Result<(), HentaiError> {
    let bindings = artwork_pages::Entity::find()
        .filter(artwork_pages::Column::ImageSetImageId.is_in(page_ids.to_vec()))
        .all(txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut touched: HashSet<String> = HashSet::new();
    for page in &bindings {
        touched.insert(page.artwork_id.clone());
    }
    artwork_pages::Entity::delete_many()
        .filter(artwork_pages::Column::ImageSetImageId.is_in(page_ids.to_vec()))
        .exec(txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut emptied = Vec::new();
    for artwork_id in touched {
        if load_pages(txn, &artwork_id).await?.is_empty() {
            emptied.push(artwork_id);
        } else {
            renumber_pages(txn, &artwork_id).await?;
        }
    }
    delete_artworks_refreshing_cache(txn, &emptied).await
}

async fn renumber_pages(txn: &DatabaseTransaction, artwork_id: &str) -> Result<(), HentaiError> {
    let pages = load_pages(txn, artwork_id).await?;
    for (sort_order, page) in pages.into_iter().enumerate() {
        let mut active: artwork_pages::ActiveModel = page.into();
        active.sort_order = Set(usize_to_i64(sort_order));
        active.update(txn).await.map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Auto-catalog every unowned Image set image in `library_id` (strategy A).
///
/// Called after sync plan apply (and usable for post-migration backfill). Never regroups
/// images that already belong to an Artwork.
pub(crate) async fn auto_catalog_unowned_images(
    txn: &DatabaseTransaction,
    library_id: &str,
) -> Result<(), HentaiError> {
    let unowned = image_set_images::Entity::find().from_raw_sql(Statement::from_sql_and_values(
        DatabaseBackend::Sqlite,
        "SELECT i.* FROM image_set_images i          WHERE i.library_id = ? AND NOT EXISTS (              SELECT 1 FROM artwork_pages p WHERE p.image_set_image_id = i.image_set_image_id)          ORDER BY i.image_set_id, i.sort_order, i.image_set_image_id",
        [Value::String(Some(Box::new(library_id.to_string())))],
    ))
    .all(txn)
    .await
    .map_err(|e| map_db_err(&e))?;

    let mut by_set: HashMap<String, Vec<&image_set_images::Model>> = HashMap::new();
    for image in &unowned {
        by_set
            .entry(image.image_set_id.clone())
            .or_default()
            .push(image);
    }
    if by_set.is_empty() {
        return Ok(());
    }

    let now = millis_now();
    for (image_set_id, unowned) in by_set {
        catalog_unowned_in_set(txn, library_id, &image_set_id, &unowned, now).await?;
    }
    Ok(())
}

async fn catalog_unowned_in_set(
    txn: &DatabaseTransaction,
    library_id: &str,
    image_set_id: &str,
    unowned: &[&image_set_images::Model],
    now: i64,
) -> Result<(), HentaiError> {
    let next_sort = next_artwork_sort_order(txn, image_set_id).await?;

    // Group `_pN` unowned by id; leftover → 1:1.
    let mut pn_groups: BTreeMap<String, Vec<(&image_set_images::Model, PnMatch)>> = BTreeMap::new();
    let mut singles: Vec<&image_set_images::Model> = Vec::new();
    for image in unowned {
        match parse_pn(&image.name) {
            Some(m) => pn_groups
                .entry(m.group_id.clone())
                .or_default()
                .push((image, m)),
            None => singles.push(image),
        }
    }

    let mut sort_order = next_sort;
    for (group_id, mut members) in pn_groups {
        members.sort_by_key(|(_, m)| m.page);
        let title = members[0].1.title.clone();
        let seed = format!("pn:{group_id}:{now}:{sort_order}");
        let id = ids::artwork_id(library_id, image_set_id, &seed, now);
        let page_ids: Vec<&str> = members
            .iter()
            .map(|(img, _)| img.image_set_image_id.as_str())
            .collect();
        insert_artwork_with_pages(
            txn,
            library_id,
            image_set_id,
            &id,
            &title,
            sort_order,
            &page_ids,
        )
        .await?;
        sort_order = sort_order.saturating_add(1);
    }

    for image in singles {
        let title = default_one_to_one_title(&image.name);
        let seed = format!("1:1:{}:{sort_order}", image.image_set_image_id);
        let id = ids::artwork_id(library_id, image_set_id, &seed, now);
        insert_artwork_with_pages(
            txn,
            library_id,
            image_set_id,
            &id,
            &title,
            sort_order,
            &[image.image_set_image_id.as_str()],
        )
        .await?;
        sort_order = sort_order.saturating_add(1);
    }
    Ok(())
}

async fn next_artwork_sort_order<C: ConnectionTrait>(
    db: &C,
    image_set_id: &str,
) -> Result<i64, HentaiError> {
    Ok(artworks::Entity::find()
        .filter(artworks::Column::ImageSetId.eq(image_set_id))
        .order_by_desc(artworks::Column::SortOrder)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .map_or(0, |row| row.sort_order.saturating_add(1)))
}

async fn insert_artwork_with_pages(
    txn: &DatabaseTransaction,
    library_id: &str,
    image_set_id: &str,
    artwork_id: &str,
    title: &str,
    sort_order: i64,
    page_ids: &[&str],
) -> Result<(), HentaiError> {
    debug_assert_ne!(page_ids, &[] as &[&str]);
    let row = artworks::ActiveModel {
        artwork_id: Set(artwork_id.to_string()),
        library_id: Set(library_id.to_string()),
        image_set_id: Set(image_set_id.to_string()),
        title: Set(title.to_string()),
        sort_order: Set(sort_order),
        trashed: Set(false),
        trashed_at: Set(None),
    };
    row.insert(txn).await.map_err(|e| map_db_err(&e))?;
    for (page_order, page_id) in page_ids.iter().enumerate() {
        let page = artwork_pages::ActiveModel {
            artwork_id: Set(artwork_id.to_string()),
            image_set_image_id: Set((*page_id).to_string()),
            sort_order: Set(usize_to_i64(page_order)),
            trashed: Set(false),
            trashed_at: Set(None),
        };
        page.insert(txn).await.map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Public helper used by tests / future migration backfill entry points.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn backfill_artworks_for_library(library_id: &str) -> Result<(), HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    auto_catalog_unowned_images(&txn, library_id).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

#[cfg(test)]
mod parse_tests {
    use super::*;

    #[test]
    fn parses_pn_examples() {
        let a = parse_pn("131992113_p0-櫻木真乃.png").expect("a");
        assert_eq!(a.group_id, "131992113");
        assert_eq!(a.page, 0);
        assert_eq!(a.title, "櫻木真乃");

        let b = parse_pn("119301095_p3-94. 孕ませ奴隷セレナ.png").expect("b");
        assert_eq!(b.group_id, "119301095");
        assert_eq!(b.page, 3);
        assert_eq!(b.title, "94. 孕ませ奴隷セレナ");
    }

    #[test]
    fn rejects_non_pn() {
        assert!(parse_pn("loose.jpg").is_none());
        assert!(parse_pn("123_p0.png").is_none());
    }
}
