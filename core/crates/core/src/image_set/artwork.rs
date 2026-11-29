//! Artwork catalog: membership, auto-catalog, list (ADR-0079 / #681).

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::OnceLock;

use regex::Regex;
use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, DatabaseTransaction, EntityTrait, QueryFilter,
    QueryOrder, Set, TransactionTrait,
};

use url::Url;

use crate::db::{connection, map_db_err};
use crate::entity::{artwork_links, artwork_pages, artworks, image_set_images};
use crate::error::HentaiError;
use crate::library_write::with_library_write;
use crate::util::millis_now;

use super::artwork_facets::delete_artworks_refreshing_cache;
use super::ids;
use super::workspace::require_set;

const MAX_ARTWORK_LINKS: usize = 50;

/// Basename without extension matching `^(?<id>\d+)_p(?<page>\d+)-(?<title>.+)$`.
#[derive(Debug, Clone, PartialEq, Eq)]
struct PnMatch {
    group_id: String,
    page: u64,
    title: String,
}

fn pn_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"^(?<id>\d+)_p(?<page>\d+)-(?<title>.+)$").expect("pn regex")
    })
}

fn stem_without_extension(basename: &str) -> &str {
    match basename.rsplit_once('.') {
        Some((stem, ext)) if !stem.is_empty() && !ext.is_empty() && !ext.contains('/') => stem,
        _ => basename,
    }
}

fn parse_pn(basename: &str) -> Option<PnMatch> {
    let stem = stem_without_extension(basename);
    let caps = pn_regex().captures(stem)?;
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
    let mut out = Vec::with_capacity(rows.len());
    for row in rows {
        let pages = load_pages(&db, &row.artwork_id).await?;
        let visible: Vec<String> = pages
            .iter()
            .filter(|p| !p.trashed)
            .map(|p| p.image_set_image_id.clone())
            .collect();
        if visible.is_empty() {
            continue;
        }
        let links = load_links(&db, &row.artwork_id).await?;
        out.push(ArtworkDto {
            artwork_id: row.artwork_id,
            library_id: row.library_id,
            image_set_id: row.image_set_id,
            title: row.title,
            sort_order: row.sort_order,
            trashed: row.trashed,
            page_image_ids: visible,
            links,
        });
    }
    Ok(out)
}

/// Create Artwork from selected pages (must be non-empty). Pages move from their current Artworks;
/// empty source Artworks are deleted.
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
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        require_set(&txn, library_id, image_set_id).await?;
        validate_pages_in_set(&txn, library_id, image_set_id, page_image_ids).await?;
        reject_trashed_pages(&txn, page_image_ids).await?;
        let resolved_title = resolve_create_title(title, page_image_ids, now);
        let sort_order = next_artwork_sort_order(&txn, image_set_id).await?;
        let seed = format!("create:{now}:{sort_order}");
        let id = ids::artwork_id(library_id, image_set_id, &seed, now);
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
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(ArtworkDto {
            artwork_id: id,
            library_id: library_id.to_string(),
            image_set_id: image_set_id.to_string(),
            title: resolved_title,
            sort_order,
            trashed: false,
            page_image_ids: page_image_ids.to_vec(),
            links: Vec::new(),
        })
    })
    .await
}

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
                sort_order: Set(sort_order as i64),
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
                return Err(HentaiError::validation(format!("排序列表含重复 Artwork: {id}")));
            }
        }
        let by_id: HashMap<&str, &artworks::Model> =
            rows.iter().map(|r| (r.artwork_id.as_str(), r)).collect();
        for (sort_order, id) in ordered_artwork_ids.iter().enumerate() {
            let row = by_id[id.as_str()];
            let mut active: artworks::ActiveModel = (*row).clone().into();
            active.sort_order = Set(sort_order as i64);
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Authoritative full membership page reorder.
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
        let known: HashSet<&str> = pages.iter().map(|p| p.image_set_image_id.as_str()).collect();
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
            let row = by_id[id.as_str()];
            let mut active: artwork_pages::ActiveModel = (*row).clone().into();
            active.sort_order = Set(sort_order as i64);
            active.update(&txn).await.map_err(|e| map_db_err(&e))?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Append pages from `source_artwork_ids` onto `target_artwork_id`; delete emptied sources.
pub async fn merge_artworks(
    library_id: &str,
    target_artwork_id: &str,
    source_artwork_ids: &[String],
) -> Result<ArtworkDto, HentaiError> {
    if source_artwork_ids.is_empty() {
        return Err(HentaiError::validation("合并源不能为空".to_string()));
    }
    if source_artwork_ids.iter().any(|id| id == target_artwork_id) {
        return Err(HentaiError::validation("不能将 Artwork 合并到自身".to_string()));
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
            .map(|m| m.saturating_add(1))
            .unwrap_or(0);
        for source_id in source_artwork_ids {
            let source = require_artwork(&txn, library_id, source_id).await?;
            if source.image_set_id != target.image_set_id {
                return Err(HentaiError::validation(
                    "只能合并同一图集内的 Artwork".to_string(),
                ));
            }
            let pages = load_pages(&txn, source_id).await?;
            for page in pages {
                artwork_pages::Entity::delete_many()
                    .filter(artwork_pages::Column::ArtworkId.eq(source_id))
                    .filter(
                        artwork_pages::Column::ImageSetImageId.eq(page.image_set_image_id.clone()),
                    )
                    .exec(&txn)
                    .await
                    .map_err(|e| map_db_err(&e))?;
                let row = artwork_pages::ActiveModel {
                    artwork_id: Set(target_artwork_id.to_string()),
                    image_set_image_id: Set(page.image_set_image_id),
                    sort_order: Set(next),
                    trashed: Set(page.trashed),
                    trashed_at: Set(page.trashed_at),
                };
                row.insert(&txn).await.map_err(|e| map_db_err(&e))?;
                next = next.saturating_add(1);
            }
        }
        delete_artworks_refreshing_cache(&txn, source_artwork_ids).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        list_one_artwork(library_id, target_artwork_id).await
    })
    .await
}

/// Move selected pages out of `artwork_id` into a new Artwork. Source must retain ≥1 page.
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
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let source = require_artwork(&txn, library_id, artwork_id).await?;
        let pages = load_pages(&txn, artwork_id).await?;
        let known: HashSet<&str> = pages.iter().map(|p| p.image_set_image_id.as_str()).collect();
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
        let move_set: HashSet<&str> = page_image_ids.iter().map(String::as_str).collect();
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
        let _ = move_set;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(ArtworkDto {
            artwork_id: new_id,
            library_id: library_id.to_string(),
            image_set_id: source.image_set_id,
            title: resolved_title,
            sort_order,
            trashed: false,
            page_image_ids: page_image_ids.to_vec(),
            links: Vec::new(),
        })
    })
    .await
}

/// Move pages to `to_artwork_id`. If source empties, delete it. Removing without a target
/// creates a new single-page Artwork per ADR no-orphan rule — use [`split_artwork`] instead.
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
            .map(|m| m.saturating_add(1))
            .unwrap_or(0);
        let by_id: HashMap<String, artwork_pages::Model> = from_pages
            .into_iter()
            .map(|p| (p.image_set_image_id.clone(), p))
            .collect();
        for id in page_image_ids {
            let page = by_id.get(id).expect("validated");
            artwork_pages::Entity::delete_many()
                .filter(artwork_pages::Column::ArtworkId.eq(from_artwork_id))
                .filter(artwork_pages::Column::ImageSetImageId.eq(id.clone()))
                .exec(&txn)
                .await
                .map_err(|e| map_db_err(&e))?;
            let row = artwork_pages::ActiveModel {
                artwork_id: Set(to_artwork_id.to_string()),
                image_set_image_id: Set(page.image_set_image_id.clone()),
                sort_order: Set(next),
                trashed: Set(page.trashed),
                trashed_at: Set(page.trashed_at),
            };
            row.insert(&txn).await.map_err(|e| map_db_err(&e))?;
            next = next.saturating_add(1);
        }
        let remaining = load_pages(&txn, from_artwork_id).await?;
        if remaining.is_empty() {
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
    let pages = load_pages(&db, artwork_id).await?;
    let links = load_links(&db, artwork_id).await?;
    Ok(ArtworkDto {
        artwork_id: row.artwork_id,
        library_id: row.library_id,
        image_set_id: row.image_set_id,
        title: row.title,
        sort_order: row.sort_order,
        trashed: row.trashed,
        page_image_ids: pages
            .into_iter()
            .filter(|p| !p.trashed)
            .map(|p| p.image_set_image_id)
            .collect(),
        links,
    })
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
    let parsed = Url::parse(&trimmed)
        .map_err(|_| HentaiError::validation("链接格式无效".to_string()))?;
    if parsed.host_str().unwrap_or("").is_empty() {
        return Err(HentaiError::validation("链接主机无效".to_string()));
    }
    Ok(trimmed)
}

fn resolve_create_title(title: Option<&str>, page_ids: &[String], now: i64) -> String {
    title
        .map(str::trim)
        .filter(|t| !t.is_empty())
        .map(str::to_string)
        .unwrap_or_else(|| format!("作品-{now}-{}", page_ids.len()))
}

async fn require_artwork<C: ConnectionTrait>(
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
        return Err(HentaiError::validation("Artwork 不属于该图集库".to_string()));
    }
    Ok(row)
}

async fn load_pages<C: ConnectionTrait>(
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
async fn detach_pages(
    txn: &DatabaseTransaction,
    page_ids: &[String],
) -> Result<(), HentaiError> {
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

async fn renumber_pages(
    txn: &DatabaseTransaction,
    artwork_id: &str,
) -> Result<(), HentaiError> {
    let pages = load_pages(txn, artwork_id).await?;
    for (sort_order, page) in pages.into_iter().enumerate() {
        let mut active: artwork_pages::ActiveModel = page.into();
        active.sort_order = Set(sort_order as i64);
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
    let images = image_set_images::Entity::find()
        .filter(image_set_images::Column::LibraryId.eq(library_id))
        .all(txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    if images.is_empty() {
        return Ok(());
    }
    let owned: HashSet<String> = artwork_pages::Entity::find()
        .filter(
            artwork_pages::Column::ImageSetImageId
                .is_in(images.iter().map(|i| i.image_set_image_id.clone())),
        )
        .all(txn)
        .await
        .map_err(|e| map_db_err(&e))?
        .into_iter()
        .map(|p| p.image_set_image_id)
        .collect();

    let mut by_set: HashMap<String, Vec<&image_set_images::Model>> = HashMap::new();
    for image in &images {
        if owned.contains(&image.image_set_image_id) {
            continue;
        }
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
        let title = members
            .first()
            .map(|(_, m)| {
                if m.title.is_empty() {
                    group_id.clone()
                } else {
                    m.title.clone()
                }
            })
            .unwrap_or_else(|| group_id.clone());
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
        .map(|row| row.sort_order.saturating_add(1))
        .unwrap_or(0))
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
    debug_assert!(!page_ids.is_empty());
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
            sort_order: Set(page_order as i64),
            trashed: Set(false),
            trashed_at: Set(None),
        };
        page.insert(txn).await.map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Public helper used by tests / future migration backfill entry points.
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
