use std::collections::{HashMap, HashSet};

use sea_orm::{
    ColumnTrait, ConnectionTrait, DatabaseConnection, EntityTrait, PaginatorTrait, QueryFilter,
    QueryOrder, Statement, TransactionTrait,
};

use sea_orm::sea_query::Expr;

use crate::comic::visibility::{series_browsable_sql, visible_comic_id_sql, visible_comic_sql};
use crate::comic::{
    load_comics_ordered, paginate, search_comic_ids_by_tag_expression, ComicAuthorDto, ComicDto,
    PageRequestDto,
};
use crate::db::{connection, map_db_err};
use crate::entity::{prelude::*, series, series_items};
use crate::error::HentaiError;

use super::dto::{SeriesFilterDto, SeriesSortOptionDto};
use super::grouping::SeriesGrouping;
use super::page_query::{build_count_query, build_ids_page_query};
use crate::comic_id::normalize_path_for_key;

#[derive(Debug, Clone)]
pub struct SeriesItemDto {
    pub series_id: String,
    pub comic_id: String,
    pub sort_order: f64,
    pub sort_order_locked: bool,
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SeriesMetaLocks {
    pub name: bool,
    pub serialization_status: bool,
    pub total_count: bool,
}

#[derive(Debug, Clone)]
pub struct SeriesDto {
    pub series_id: String,
    pub folder_path: String,
    pub name: String,
    pub serialization_status: String,
    pub total_count: Option<i32>,
    pub locks: SeriesMetaLocks,
    pub items: Vec<SeriesItemDto>,
}

#[derive(Debug, Clone)]
pub struct PagedSeriesResultDto {
    pub items: Vec<SeriesDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

/// 库浏览系列列表瘦投影：不含成员 items，只带可见成员数。
#[derive(Debug, Clone)]
pub struct SeriesBrowseItemDto {
    pub series_id: String,
    pub name: String,
    pub volume_count: i32,
    pub search_snippet: Option<String>,
}

#[derive(Debug, Clone)]
pub struct PagedSeriesBrowseResultDto {
    pub items: Vec<SeriesBrowseItemDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
    pub suggestions: Vec<crate::search::SearchRelaxSuggestionDto>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct SeriesComicsMetadataDto {
    /// 成员 Comic 的 Author 引用投影并集（按 id 去重，`name` 升序）。
    pub authors: Vec<ComicAuthorDto>,
    pub tags: Vec<String>,
    pub has_r18: bool,
    /// Member order + first-seen dedupe (flattened across member Language lists).
    pub languages: Vec<String>,
    /// Member order + first-seen dedupe (within each member: alphabetical like Comic DTO).
    pub parodies: Vec<String>,
    /// Member order + first-seen dedupe (within each member: alphabetical like Comic DTO).
    pub characters: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct SeriesComicPageItemDto {
    pub comic: ComicDto,
    pub sort_order: f64,
    pub sort_order_locked: bool,
}

#[derive(Debug, Clone)]
pub struct PagedSeriesComicsResultDto {
    pub items: Vec<SeriesComicPageItemDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

/// 由 comicId 派生的阅读器用系列上下文（ADR-0005）。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SeriesReadingContextDto {
    pub series_id: String,
    pub series_name: String,
    pub ordered_comic_ids: Vec<String>,
    pub current_index: i32,
}

/// Counts all series.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn count_all_series() -> Result<i64, HentaiError> {
    let db = connection()?;
    Series::find()
        .filter(Expr::cust(series_browsable_sql("series.series_id")))
        .count(&db)
        .await
        .map_err(|e| map_db_err(&e))
        .map(crate::util::u64_to_i64)
}

/// Fetches a page of series.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_series_page(
    request: PageRequestDto,
    filter: SeriesFilterDto,
    grouping: SeriesGrouping,
    sort: SeriesSortOptionDto,
) -> Result<PagedSeriesResultDto, HentaiError> {
    let page = fetch_series_page_ids(request, filter, grouping, sort).await?;
    let db = connection()?;
    let items = load_series_by_ids(&db, page.series_ids).await?;
    Ok(PagedSeriesResultDto {
        items,
        total_count: page.total_count,
        page: page.page,
        page_size: page.page_size,
    })
}

/// 库浏览系列列表：不加载成员 items，只返回名称与可见成员数。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_series_browse_page(
    request: PageRequestDto,
    filter: SeriesFilterDto,
    grouping: SeriesGrouping,
    sort: SeriesSortOptionDto,
) -> Result<PagedSeriesBrowseResultDto, HentaiError> {
    let query = filter.query.clone();
    let library_id = filter.library_id.clone();
    let has_facets = series_filter_has_active_facets(&filter);
    let page = fetch_series_page_ids(request, filter, grouping, sort).await?;
    let db = connection()?;
    let mut items = load_series_browse_by_ids(&db, page.series_ids.clone()).await?;
    if let Some(ref q) = query {
        if !q.trim().is_empty() {
            let snippets = crate::search::series_snippets_for_ids(&db, &page.series_ids, q).await?;
            for item in &mut items {
                item.search_snippet = snippets.get(&item.series_id).cloned();
            }
        }
    }
    // Suggestions are best-effort: never fail an empty browse page on dictionary SQL.
    let suggestions = if page.total_count == 0 {
        if let Some(ref q) = query {
            if q.trim().is_empty() {
                vec![]
            } else {
                match crate::search::suggest_series_browse_relaxations(
                    &db,
                    q,
                    has_facets,
                    library_id.as_deref(),
                )
                .await
                {
                    Ok(s) => s,
                    Err(err) => {
                        tracing::warn!(error = %err, "series browse relax suggestions failed");
                        vec![]
                    }
                }
            }
        } else {
            vec![]
        }
    } else {
        vec![]
    };
    Ok(PagedSeriesBrowseResultDto {
        items,
        total_count: page.total_count,
        page: page.page,
        page_size: page.page_size,
        suggestions,
    })
}

fn series_filter_has_active_facets(filter: &SeriesFilterDto) -> bool {
    filter.r18_only || !filter.show_r18 || filter.serialization_status.is_some()
}

struct SeriesPageIds {
    series_ids: Vec<String>,
    total_count: i64,
    page: i32,
    page_size: i32,
}

async fn fetch_series_page_ids(
    request: PageRequestDto,
    filter: SeriesFilterDto,
    grouping: SeriesGrouping,
    sort: SeriesSortOptionDto,
) -> Result<SeriesPageIds, HentaiError> {
    let db = connection()?;
    let mut filter = filter.normalized();
    filter.library_id = crate::library::resolve_browse_library_id(filter.library_id).await?;
    if filter.library_id.is_none() {
        return Ok(SeriesPageIds {
            series_ids: vec![],
            total_count: 0,
            page: 1,
            page_size: request.page_size.max(1),
        });
    }
    let total_count = count_filtered_series(&db, &filter).await?;
    let window = paginate(&request, total_count).clamped();
    if total_count <= 0 {
        return Ok(SeriesPageIds {
            series_ids: vec![],
            total_count: 0,
            page: 1,
            page_size: window.page_size,
        });
    }
    let prefer_root_folder_path = resolve_prefer_root_folder_path(&filter).await?;
    let ids_query = build_ids_page_query(
        &filter,
        &sort,
        grouping,
        prefer_root_folder_path.as_deref(),
        window.page_size,
        crate::util::i64_to_i32(window.offset),
    );
    let series_ids = query_series_ids(&db, &ids_query).await?;
    Ok(SeriesPageIds {
        series_ids,
        total_count,
        page: window.page,
        page_size: window.page_size,
    })
}

async fn resolve_prefer_root_folder_path(
    filter: &SeriesFilterDto,
) -> Result<Option<String>, HentaiError> {
    if !filter.prefer_library_root_series {
        return Ok(None);
    }
    let Some(library_id) = filter.library_id.as_deref() else {
        return Ok(None);
    };
    let Some(library) = crate::library::find_library_by_id(library_id).await? else {
        return Ok(None);
    };
    Ok(Some(normalize_path_for_key(&library.root_path)))
}

async fn count_filtered_series(
    db: &DatabaseConnection,
    filter: &SeriesFilterDto,
) -> Result<i64, HentaiError> {
    let query = build_count_query(filter);
    let stmt =
        Statement::from_sql_and_values(sea_orm::DatabaseBackend::Sqlite, query.sql, query.values);
    let row = db
        .query_one(stmt)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::db_query_failed("series count 无结果", None))?;
    row.try_get_by_index::<i64>(0)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}

async fn query_series_ids(
    db: &DatabaseConnection,
    query: &super::page_query::PageSqlQuery,
) -> Result<Vec<String>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        query.sql.clone(),
        query.values.clone(),
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            row.try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
        .collect()
}

/// Fetches a page of series comics.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_series_comics_page(
    series_id: &str,
    request: PageRequestDto,
) -> Result<PagedSeriesComicsResultDto, HentaiError> {
    let db = connection()?;
    if !series_exists(&db, series_id).await? {
        return Ok(PagedSeriesComicsResultDto {
            items: vec![],
            total_count: 0,
            page: 1,
            page_size: request.page_size.max(1),
        });
    }
    let total_count = count_series_items(&db, series_id).await?;
    let window = paginate(&request, total_count).clamped();
    if total_count <= 0 {
        return Ok(PagedSeriesComicsResultDto {
            items: vec![],
            total_count: 0,
            page: 1,
            page_size: window.page_size,
        });
    }
    let id_orders = query_series_comic_id_orders_page(
        &db,
        series_id,
        window.page_size,
        crate::util::i64_to_i32(window.offset),
    )
    .await?;
    let comic_ids: Vec<String> = id_orders.iter().map(|(id, _, _)| id.clone()).collect();
    let order_by_id: HashMap<String, (f64, bool)> = id_orders
        .into_iter()
        .map(|(id, sort_order, locked)| (id, (sort_order, locked)))
        .collect();
    let comics = load_comics_ordered(&db, comic_ids).await?;
    let items = comics
        .into_iter()
        .map(|comic| {
            let (sort_order, sort_order_locked) = order_by_id
                .get(&comic.comic_id)
                .copied()
                .unwrap_or((0.0, false));
            SeriesComicPageItemDto {
                comic,
                sort_order,
                sort_order_locked,
            }
        })
        .collect();
    Ok(PagedSeriesComicsResultDto {
        items,
        total_count,
        page: window.page,
        page_size: window.page_size,
    })
}

/// Fetches the series comics metadata.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_series_comics_metadata(
    series_id: &str,
) -> Result<SeriesComicsMetadataDto, HentaiError> {
    let db = connection()?;
    if !series_exists(&db, series_id).await? {
        return Ok(SeriesComicsMetadataDto::default());
    }
    let (languages, parodies, characters) =
        query_series_language_parody_character(&db, series_id).await?;
    Ok(SeriesComicsMetadataDto {
        authors: query_series_author_names(&db, series_id).await?,
        tags: query_series_tag_names(&db, series_id).await?,
        has_r18: query_series_has_r18(&db, series_id).await?,
        languages,
        parodies,
        characters,
    })
}

/// Finds the series by ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_series_by_id(series_id: &str) -> Result<Option<SeriesDto>, HentaiError> {
    let db = connection()?;
    let exists = Series::find_by_id(series_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    if exists.is_none() {
        return Ok(None);
    }
    let mut list = load_series_by_ids(&db, vec![series_id.to_string()]).await?;
    Ok(list.pop())
}

/// 按 comicId 反查成员归属（`series_items.comic_id` 唯一，故至多一行）；无归属返回 None。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_series_item_by_comic_id(
    comic_id: &str,
) -> Result<Option<SeriesItemDto>, HentaiError> {
    let comic_id = comic_id.trim();
    if comic_id.is_empty() {
        return Ok(None);
    }
    let db = connection()?;
    let row = SeriesItems::find()
        .filter(series_items::Column::ComicId.eq(comic_id))
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(|row| SeriesItemDto {
        series_id: row.series_id,
        comic_id: row.comic_id,
        sort_order: row.sort_order,
        sort_order_locked: row.sort_order_locked,
    }))
}

/// Gets the series reading context by comic ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn get_series_reading_context_by_comic_id(
    comic_id: &str,
) -> Result<Option<SeriesReadingContextDto>, HentaiError> {
    let comic_id = comic_id.trim();
    if comic_id.is_empty() {
        return Ok(None);
    }
    let db = connection()?;
    let membership = SeriesItems::find()
        .filter(series_items::Column::ComicId.eq(comic_id))
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let Some(membership) = membership else {
        return Ok(None);
    };
    let series = Series::find_by_id(membership.series_id.clone())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let Some(series) = series else {
        return Ok(None);
    };
    let ordered_comic_ids = query_all_series_comic_ids(&db, &series.series_id).await?;
    let current_index = ordered_comic_ids
        .iter()
        .position(|id| id == comic_id)
        .map_or(0, crate::util::usize_to_i32);
    Ok(Some(SeriesReadingContextDto {
        series_id: series.series_id,
        series_name: series.name,
        ordered_comic_ids,
        current_index,
    }))
}

/// 单个成员在批量重排里的先验状态（ADR-0006 / #121）。
#[derive(Debug, Clone)]
struct ReorderMember {
    comic_id: String,
    sort_order: f64,
    locked: bool,
}

/// 锚点 + 夹缝插值：给定「新完整顺序」下各成员的先验 `(sort_order, locked)`，
/// 计算落库用的新 `sort_order` 序列，尽量保留已锁成员的原数值。
///
/// 规则（#121）：
/// - 从左到右贪心选锚点：已锁且其原 `sort_order` 严格大于「上一个已保留锚点」的成员保留原值；
/// - 未锁成员、以及会破坏严格递增的已锁成员，改由锚点间夹缝线性插值重算；
/// - 首锚点之前 / 末锚点之后按 1.0 步长外推；
/// - 若无任何锚点，退化为 1..n 顺序编号。
///
/// 返回值与输入等长、严格递增。调用方负责把本次所有成员一律置为 `locked=true`。
fn interpolate_reordered_values(members: &[ReorderMember]) -> Vec<f64> {
    let n = members.len();
    let mut result = vec![0.0_f64; n];

    let mut anchor_indices: Vec<usize> = Vec::new();
    let mut last_anchor_value = f64::NEG_INFINITY;
    for (i, member) in members.iter().enumerate() {
        if member.locked && member.sort_order.is_finite() && member.sort_order > last_anchor_value {
            anchor_indices.push(i);
            last_anchor_value = member.sort_order;
            result[i] = member.sort_order;
        }
    }

    if anchor_indices.is_empty() {
        for (i, slot) in result.iter_mut().enumerate() {
            *slot = crate::util::usize_to_f64(i + 1);
        }
        return result;
    }

    // 首锚点之前：向下外推，保持 < 首锚点值且严格递增。
    let first = anchor_indices[0];
    let first_value = members[first].sort_order;
    // At large magnitudes one unit can round back to the anchor itself.
    for j in (0..first).rev() {
        result[j] =
            (first_value - crate::util::usize_to_f64(first - j)).min(result[j + 1].next_down());
    }

    // 相邻锚点之间：线性夹缝插值。
    for window in anchor_indices.windows(2) {
        let left = window[0];
        let right = window[1];
        let left_value = members[left].sort_order;
        let right_value = members[right].sort_order;
        let count = right - left - 1;
        if count > 0 {
            let span = right_value - left_value;
            let width = crate::util::usize_to_f64(right - left);
            for t in 1..=count {
                let ratio = crate::util::usize_to_f64(t) / width;
                let value = if span.is_finite() {
                    left_value + span * ratio
                } else {
                    // Opposite signs can overflow the distance even for finite anchors.
                    left_value * (1.0 - ratio) + right_value * ratio
                };
                result[left + t] = value.max(result[left + t - 1].next_up());
            }
            // Reserve room up to the right anchor if rounding consumed the last gap.
            for i in (left + 1..right).rev() {
                result[i] = result[i].min(result[i + 1].next_down());
            }
        }
    }

    // 末锚点之后：向上外推。
    if let Some(&last) = anchor_indices.last() {
        let last_value = members[last].sort_order;
        for t in 1..=(n - 1 - last) {
            result[last + t] =
                (last_value + crate::util::usize_to_f64(t)).max(result[last + t - 1].next_up());
        }
    }

    result
}

/// 批量按 `ordered_comic_ids` 重排系列成员（Series reorder mode 落库路径，#121）。
///
/// 语义：写入完整新序的 `sort_order`（锚点 + 夹缝插值，尽量保留已锁成员原值），
/// 并将本次提交的所有成员一律置为 `sort_order_locked = true`，
/// 使后续 Library sync 不再按文件名覆盖该顺序。整批在单事务内提交。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn set_series_items_order(
    series_id: &str,
    ordered_comic_ids: Vec<String>,
) -> Result<(), HentaiError> {
    write_series_items_order(series_id, None, ordered_comic_ids)
        .await
        .map(|_| ())
}

/// Commits a full permutation only if the visible Series order still matches the
/// caller's snapshot. Returns false for a stale snapshot or unchanged order.
///
/// # Errors
/// Returns an error for malformed permutations or database failures.
pub async fn set_series_items_order_checked(
    series_id: &str,
    expected_comic_ids: Vec<String>,
    ordered_comic_ids: Vec<String>,
) -> Result<bool, HentaiError> {
    write_series_items_order(series_id, Some(&expected_comic_ids), ordered_comic_ids).await
}

async fn write_series_items_order(
    series_id: &str,
    expected: Option<&[String]>,
    ordered_comic_ids: Vec<String>,
) -> Result<bool, HentaiError> {
    let series_id = series_id.trim();
    if series_id.is_empty() {
        return Err(HentaiError::validation("系列标识无效".to_string()));
    }
    let db = connection()?;

    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let mut query = SeriesItems::find().filter(series_items::Column::SeriesId.eq(series_id));
    if expected.is_some() {
        // Match the visibility and tie breaker of list_series_ordered_comic_ids.
        query = query
            .filter(Expr::cust(visible_comic_id_sql("series_items.comic_id")))
            .order_by_asc(series_items::Column::SortOrder)
            .order_by_asc(series_items::Column::ComicId);
    }
    let existing_rows = query.all(&txn).await.map_err(|e| map_db_err(&e))?;
    if let Some(snapshot) = expected {
        if existing_rows.iter().map(|row| &row.comic_id).ne(snapshot)
            || snapshot == ordered_comic_ids
        {
            return Ok(false);
        }
    }
    let mut state: HashMap<String, (f64, bool)> = existing_rows
        .into_iter()
        .map(|row| (row.comic_id, (row.sort_order, row.sort_order_locked)))
        .collect();

    let mut members: Vec<ReorderMember> = Vec::new();
    for comic_id in ordered_comic_ids {
        let key = if expected.is_some() {
            comic_id.as_str()
        } else {
            comic_id.trim()
        };
        let Some((comic_id, (sort_order, locked))) = state.remove_entry(key) else {
            if expected.is_some() {
                return Err(HentaiError::validation(
                    "系列排序包含重复或无效成员".to_string(),
                ));
            }
            continue;
        };
        members.push(ReorderMember {
            comic_id,
            sort_order,
            locked,
        });
    }

    if expected.is_some() && !state.is_empty() {
        return Err(HentaiError::validation("系列排序缺少成员".to_string()));
    }
    if members.is_empty() {
        return Ok(false);
    }

    let values = interpolate_reordered_values(&members);
    if values.iter().any(|value| !value.is_finite())
        || values.windows(2).any(|pair| pair[0] >= pair[1])
    {
        return Err(HentaiError::validation(
            "无法在已锁定的排序值之间分配有效序号".to_string(),
        ));
    }

    for (member, value) in members.iter().zip(values) {
        SeriesItems::update_many()
            .col_expr(
                series_items::Column::SortOrder,
                sea_orm::sea_query::Expr::value(value),
            )
            .col_expr(
                series_items::Column::SortOrderLocked,
                sea_orm::sea_query::Expr::value(true),
            )
            .filter(series_items::Column::SeriesId.eq(series_id))
            .filter(series_items::Column::ComicId.eq(&member.comic_id))
            .exec(&txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(true)
}

/// Searches the series by keyword.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn search_series_by_keyword(
    keyword: &str,
    library_id: Option<String>,
) -> Result<Vec<SeriesDto>, HentaiError> {
    let q = keyword.trim().to_lowercase();
    if q.is_empty() {
        return Ok(vec![]);
    }
    let Some(library_id) = crate::library::resolve_browse_library_id(library_id).await? else {
        return Ok(vec![]);
    };
    let db = connection()?;
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT series_id FROM series \
             WHERE library_id = ? AND (lower(name) LIKE ? OR lower(folder_path) LIKE ?) AND {}",
            series_browsable_sql("series.series_id")
        ),
        vec![
            sea_orm::Value::String(Some(Box::new(library_id))),
            sea_orm::Value::String(Some(Box::new(format!("%{q}%")))),
            sea_orm::Value::String(Some(Box::new(format!("%{q}%")))),
        ],
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    let ids: Vec<String> = rows
        .into_iter()
        .filter_map(|row| row.try_get_by_index::<String>(0).ok())
        .collect();
    load_series_by_ids(&db, ids).await
}

/// Searches the series by tag expression.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn search_series_by_tag_expression(
    must_include: Vec<String>,
    optional_or: Vec<String>,
    must_exclude: Vec<String>,
    library_id: Option<String>,
) -> Result<Vec<SeriesDto>, HentaiError> {
    let comic_ids =
        search_comic_ids_by_tag_expression(must_include, optional_or, must_exclude, library_id)
            .await?;
    if comic_ids.is_empty() {
        return Ok(vec![]);
    }
    let db = connection()?;
    let rows = SeriesItems::find()
        .filter(series_items::Column::ComicId.is_in(comic_ids))
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut ids = std::collections::BTreeSet::new();
    for row in rows {
        ids.insert(row.series_id);
    }
    load_series_by_ids(&db, ids.into_iter().collect()).await
}

async fn series_exists(db: &DatabaseConnection, series_id: &str) -> Result<bool, HentaiError> {
    Series::find_by_id(series_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))
        .map(|row| row.is_some())
}

async fn count_series_items(db: &DatabaseConnection, series_id: &str) -> Result<i64, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT COUNT(*) FROM series_items si \
             INNER JOIN comics c ON c.comic_id = si.comic_id \
             WHERE si.series_id = ? AND {}",
            visible_comic_sql("c")
        ),
        vec![sea_orm::Value::String(Some(Box::new(
            series_id.to_string(),
        )))],
    );
    let row = db
        .query_one(stmt)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::db_query_failed("series item count 无结果", None))?;
    row.try_get_by_index::<i64>(0)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}

/// 系列成员 comicId 完整有序列表（可见 comic，按 `sort_order`）。
///
/// 供 Series 页内拖拽 splice 后调用 [`set_series_items_order`]。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_series_ordered_comic_ids(series_id: &str) -> Result<Vec<String>, HentaiError> {
    let series_id = series_id.trim();
    if series_id.is_empty() {
        return Err(HentaiError::validation("系列标识无效".to_string()));
    }
    let db = connection()?;
    query_all_series_comic_ids(&db, series_id).await
}

async fn query_all_series_comic_ids(
    db: &DatabaseConnection,
    series_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT si.comic_id FROM series_items si \
             INNER JOIN comics c ON c.comic_id = si.comic_id \
             WHERE si.series_id = ? AND {} \
             ORDER BY si.sort_order ASC, si.comic_id ASC",
            visible_comic_sql("c")
        ),
        vec![sea_orm::Value::String(Some(Box::new(
            series_id.to_string(),
        )))],
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            row.try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
        .collect()
}

async fn query_series_comic_id_orders_page(
    db: &DatabaseConnection,
    series_id: &str,
    page_size: i32,
    offset: i32,
) -> Result<Vec<(String, f64, bool)>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT si.comic_id, si.sort_order, si.sort_order_locked FROM series_items si \
             INNER JOIN comics c ON c.comic_id = si.comic_id \
             WHERE si.series_id = ? AND {} \
             ORDER BY si.sort_order ASC, si.comic_id ASC \
             LIMIT ? OFFSET ?",
            visible_comic_sql("c")
        ),
        vec![
            sea_orm::Value::String(Some(Box::new(series_id.to_string()))),
            sea_orm::Value::Int(Some(page_size)),
            sea_orm::Value::Int(Some(offset)),
        ],
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            let comic_id = row
                .try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
            let sort_order = row
                .try_get_by_index::<f64>(1)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
            let locked_i64 = row
                .try_get_by_index::<i64>(2)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
            Ok((comic_id, sort_order, locked_i64 != 0))
        })
        .collect()
}

/// Walk Series members in `sort_order` / `comic_id` order; flatten Language / Parody /
/// Character lists with first-seen dedupe (US-21 / #75).
async fn query_series_language_parody_character(
    db: &DatabaseConnection,
    series_id: &str,
) -> Result<(Vec<String>, Vec<String>, Vec<String>), HentaiError> {
    let comic_ids = query_all_series_comic_ids(db, series_id).await?;
    if comic_ids.is_empty() {
        return Ok((vec![], vec![], vec![]));
    }
    let comics = load_comics_ordered(db, comic_ids).await?;
    let mut languages = Vec::new();
    let mut parodies = Vec::new();
    let mut characters = Vec::new();
    let mut seen_languages = HashSet::new();
    let mut seen_parodies = HashSet::new();
    let mut seen_characters = HashSet::new();
    for comic in comics {
        append_first_seen(&mut languages, &mut seen_languages, &comic.languages);
        append_first_seen(&mut parodies, &mut seen_parodies, &comic.parodies);
        append_first_seen(&mut characters, &mut seen_characters, &comic.characters);
    }
    Ok((languages, parodies, characters))
}

fn append_first_seen(out: &mut Vec<String>, seen: &mut HashSet<String>, values: &[String]) {
    for value in values {
        if seen.insert(value.clone()) {
            out.push(value.clone());
        }
    }
}

async fn query_series_author_names(
    db: &DatabaseConnection,
    series_id: &str,
) -> Result<Vec<ComicAuthorDto>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT DISTINCT a.id, a.name \
             FROM series_items si \
             INNER JOIN comics c ON c.comic_id = si.comic_id \
             INNER JOIN comic_authors ca ON ca.comic_id = si.comic_id \
             INNER JOIN authors a ON a.id = ca.author_id \
             WHERE si.series_id = ? AND {} \
             ORDER BY a.name ASC",
            visible_comic_sql("c")
        ),
        vec![sea_orm::Value::String(Some(Box::new(
            series_id.to_string(),
        )))],
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            let id = row
                .try_get_by_index::<i64>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
            let name = row
                .try_get_by_index::<String>(1)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
            Ok(ComicAuthorDto { id: Some(id), name })
        })
        .collect()
}

async fn query_series_tag_names(
    db: &DatabaseConnection,
    series_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT DISTINCT ct.tag_name \
             FROM series_items si \
             INNER JOIN comics c ON c.comic_id = si.comic_id \
             INNER JOIN comic_tags ct ON ct.comic_id = si.comic_id \
             WHERE si.series_id = ? AND {} \
             ORDER BY ct.tag_name ASC",
            visible_comic_sql("c")
        ),
        vec![sea_orm::Value::String(Some(Box::new(
            series_id.to_string(),
        )))],
    );
    query_string_column(db, stmt).await
}

async fn query_series_has_r18(
    db: &DatabaseConnection,
    series_id: &str,
) -> Result<bool, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!(
            "SELECT EXISTS( \
               SELECT 1 \
               FROM series_items si \
               INNER JOIN comics c ON c.comic_id = si.comic_id \
               INNER JOIN comic_meta cm ON cm.comic_id = si.comic_id \
               WHERE si.series_id = ? AND {} AND cm.content_rating = 'r18' \
             )",
            visible_comic_sql("c")
        ),
        vec![sea_orm::Value::String(Some(Box::new(
            series_id.to_string(),
        )))],
    );
    let row = db
        .query_one(stmt)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::db_query_failed("series has_r18 无结果", None))?;
    row.try_get_by_index::<i64>(0)
        .map(|value| value != 0)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}

async fn query_string_column(
    db: &DatabaseConnection,
    stmt: Statement,
) -> Result<Vec<String>, HentaiError> {
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            row.try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
        .collect()
}

async fn load_series_by_ids(
    db: &DatabaseConnection,
    ids: Vec<String>,
) -> Result<Vec<SeriesDto>, HentaiError> {
    if ids.is_empty() {
        return Ok(vec![]);
    }
    let series_rows = Series::find()
        .filter(series::Column::SeriesId.is_in(ids.clone()))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let item_rows = SeriesItems::find()
        .filter(series_items::Column::SeriesId.is_in(ids.clone()))
        .filter(Expr::cust(visible_comic_id_sql("series_items.comic_id")))
        .order_by_asc(series_items::Column::SeriesId)
        .order_by_asc(series_items::Column::SortOrder)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut items_by_series: HashMap<String, Vec<SeriesItemDto>> = HashMap::new();
    for item in item_rows {
        items_by_series
            .entry(item.series_id.clone())
            .or_default()
            .push(SeriesItemDto {
                series_id: item.series_id,
                comic_id: item.comic_id,
                sort_order: item.sort_order,
                sort_order_locked: item.sort_order_locked,
            });
    }
    let mut by_id: HashMap<String, SeriesDto> = HashMap::new();
    for row in series_rows {
        let series_id = row.series_id.clone();
        by_id.insert(
            series_id.clone(),
            SeriesDto {
                series_id,
                folder_path: row.folder_path,
                name: row.name,
                serialization_status: row.serialization_status,
                total_count: row.total_count,
                locks: SeriesMetaLocks {
                    name: row.name_locked,
                    serialization_status: row.serialization_status_locked,
                    total_count: row.total_count_locked,
                },
                items: items_by_series.remove(&row.series_id).unwrap_or_default(),
            },
        );
    }
    Ok(ids.into_iter().filter_map(|id| by_id.remove(&id)).collect())
}

async fn load_series_browse_by_ids(
    db: &DatabaseConnection,
    ids: Vec<String>,
) -> Result<Vec<SeriesBrowseItemDto>, HentaiError> {
    if ids.is_empty() {
        return Ok(vec![]);
    }
    let series_rows = Series::find()
        .filter(series::Column::SeriesId.is_in(ids.clone()))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let volume_counts = count_visible_series_members(db, &ids).await?;
    let mut titles = crate::catalog::browse_titles(db, true, &ids).await?;
    let mut by_id: HashMap<String, series::Model> = series_rows
        .into_iter()
        .map(|row| (row.series_id.clone(), row))
        .collect();
    Ok(ids
        .into_iter()
        .filter_map(|id| {
            let row = by_id.remove(&id)?;
            Some(SeriesBrowseItemDto {
                series_id: row.series_id,
                name: titles.remove(&id).unwrap_or(row.name),
                volume_count: volume_counts.get(&id).copied().unwrap_or(0),
                search_snippet: None,
            })
        })
        .collect())
}

async fn count_visible_series_members(
    db: &DatabaseConnection,
    series_ids: &[String],
) -> Result<HashMap<String, i32>, HentaiError> {
    if series_ids.is_empty() {
        return Ok(HashMap::new());
    }
    let placeholders = std::iter::repeat_n("?", series_ids.len())
        .collect::<Vec<_>>()
        .join(", ");
    let sql = format!(
        "SELECT si.series_id, COUNT(*) AS cnt \
         FROM series_items si \
         WHERE si.series_id IN ({placeholders}) \
           AND {} \
         GROUP BY si.series_id",
        visible_comic_id_sql("si.comic_id")
    );
    let values: Vec<sea_orm::Value> = series_ids
        .iter()
        .map(|id| sea_orm::Value::String(Some(Box::new(id.clone()))))
        .collect();
    let stmt = Statement::from_sql_and_values(sea_orm::DatabaseBackend::Sqlite, sql, values);
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    let mut map = HashMap::new();
    for row in rows {
        let series_id = row
            .try_get_by_index::<String>(0)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
        let count = row
            .try_get_by_index::<i64>(1)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
        map.insert(series_id, crate::util::i64_to_i32(count));
    }
    Ok(map)
}

/// Loads the home series comic order map.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn load_home_series_comic_order_map() -> Result<HashMap<String, f64>, HentaiError> {
    let db = connection()?;
    let rows = SeriesItems::find()
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut map = HashMap::new();
    for row in rows {
        map.insert(
            format!("{}|{}", row.series_id, row.comic_id),
            row.sort_order,
        );
    }
    Ok(map)
}

/// Watches for changes to home series comic order map.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn watch_home_series_comic_order_map(
    mut emit: impl FnMut(HashMap<String, f64>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let mut changes = crate::revision::subscribe();
    emit(load_home_series_comic_order_map().await?)?;
    while changes.changed().await.is_ok() {
        emit(load_home_series_comic_order_map().await?)?;
    }
    Ok(())
}

#[cfg(test)]
mod reorder_interpolation_tests {
    use super::{interpolate_reordered_values, ReorderMember};

    fn member(comic_id: &str, sort_order: f64, locked: bool) -> ReorderMember {
        ReorderMember {
            comic_id: comic_id.to_string(),
            sort_order,
            locked,
        }
    }

    fn assert_strictly_increasing(values: &[f64]) {
        for pair in values.windows(2) {
            assert!(
                pair[1] > pair[0],
                "expected strictly increasing, got {pair:?}"
            );
        }
    }

    #[test]
    fn all_unlocked_gets_baseline_numbering() {
        let members = vec![
            member("c1", 5.0, false),
            member("c2", 9.0, false),
            member("c3", 2.0, false),
        ];
        let values = interpolate_reordered_values(&members);
        assert_eq!(values, vec![1.0, 2.0, 3.0]);
    }

    #[test]
    fn keeps_locked_anchor_values_when_order_unchanged() {
        // c1 locked@1.0, c3 locked@3.0 stay; unlocked c2 interpolates between.
        let members = vec![
            member("c1", 1.0, true),
            member("c2", 7.0, false),
            member("c3", 3.0, true),
        ];
        let values = interpolate_reordered_values(&members);
        assert_eq!(values[0], 1.0);
        assert_eq!(values[2], 3.0);
        assert!(values[1] > 1.0 && values[1] < 3.0);
        assert_strictly_increasing(&values);
    }

    #[test]
    fn locked_relative_reorder_reassigns_incompatible_anchor() {
        // New order puts higher-valued locked member first; the second locked
        // member is incompatible and must be reassigned above it.
        let members = vec![member("b", 2.0, true), member("a", 1.0, true)];
        let values = interpolate_reordered_values(&members);
        assert_eq!(values[0], 2.0);
        assert!(values[1] > 2.0);
        assert_strictly_increasing(&values);
    }

    #[test]
    fn unlocked_before_first_anchor_extrapolates_below() {
        let members = vec![
            member("c1", 0.0, false),
            member("c2", 0.0, false),
            member("c3", 5.0, true),
        ];
        let values = interpolate_reordered_values(&members);
        assert_eq!(values[2], 5.0);
        assert!(values[0] < 5.0 && values[1] < 5.0);
        assert_strictly_increasing(&values);
    }
}
