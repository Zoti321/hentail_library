//! Artwork catalog: membership, auto-catalog, list (ADR-0079 / #681).

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::OnceLock;

use regex::Regex;
use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, DatabaseTransaction, EntityTrait, QueryFilter,
    QueryOrder, Set, TransactionTrait,
};

use crate::db::{connection, map_db_err};
use crate::entity::{artwork_pages, artworks, image_set_images};
use crate::error::HentaiError;
use crate::util::millis_now;
use crate::util::natural_sort::compare_filename_natural;

use super::ids::artwork_id;
use super::workspace::require_set;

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
        let pages = artwork_pages::Entity::find()
            .filter(artwork_pages::Column::ArtworkId.eq(&row.artwork_id))
            .order_by_asc(artwork_pages::Column::SortOrder)
            .order_by_asc(artwork_pages::Column::ImageSetImageId)
            .all(&db)
            .await
            .map_err(|e| map_db_err(&e))?;
        let visible: Vec<String> = pages
            .iter()
            .filter(|p| !p.trashed)
            .map(|p| p.image_set_image_id.clone())
            .collect();
        if visible.is_empty() {
            continue;
        }
        out.push(ArtworkDto {
            artwork_id: row.artwork_id,
            library_id: row.library_id,
            image_set_id: row.image_set_id,
            title: row.title,
            sort_order: row.sort_order,
            trashed: row.trashed,
            page_image_ids: visible,
            links: Vec::new(),
        });
    }
    out.sort_by(|a, b| {
        compare_filename_natural(&a.title, &b.title).then_with(|| a.artwork_id.cmp(&b.artwork_id))
    });
    Ok(out)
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
        let id = artwork_id(library_id, image_set_id, &seed, now);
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
        let id = artwork_id(library_id, image_set_id, &seed, now);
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
