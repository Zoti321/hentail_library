//! Author 稳定身份：字典、Comic 附着、Author link、详情聚合与 Author image（用户上传）。

mod image;
mod link_url;

use std::collections::HashSet;

use sea_orm::{
    ColumnTrait, ConnectionTrait, EntityTrait, PaginatorTrait, QueryFilter, QueryOrder,
    QueryResult, QuerySelect, Set, Statement, TransactionTrait, Value,
};

use crate::comic::visibility::{visible_comic_id_sql, visible_comic_sql};
use crate::comic::ComicAuthorDto;
use crate::db::{connection, map_db_err};
use crate::entity::{author_links, authors, prelude::*};
use crate::error::HentaiError;
use crate::image_cache::ImageCache;
use crate::library_write::with_library_write;
use crate::named_facet::NamedFacetFormEntry;

pub use image::{
    clear_author_image, load_author_image, load_author_image_thumbnail,
    regenerate_author_image_thumbnails, resolve_author_image, set_author_image, AuthorImageSlot,
};
pub use link_url::validate_author_link_url;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthorIdentity {
    pub id: i64,
    pub name: String,
    pub verified: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthorLinkPlatform {
    Pixiv,
    X,
    Patreon,
    Fanbox,
    Discord,
    Other,
}

impl AuthorLinkPlatform {
    #[must_use]
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Pixiv => "pixiv",
            Self::X => "x",
            Self::Patreon => "patreon",
            Self::Fanbox => "fanbox",
            Self::Discord => "discord",
            Self::Other => "other",
        }
    }

    /// Parses an author platform name.
    ///
    /// # Errors
    ///
    /// Returns an error if the platform name is unsupported.
    pub fn parse(raw: &str) -> Result<Self, HentaiError> {
        match raw.trim() {
            "pixiv" => Ok(Self::Pixiv),
            "x" => Ok(Self::X),
            "patreon" => Ok(Self::Patreon),
            "fanbox" => Ok(Self::Fanbox),
            "discord" => Ok(Self::Discord),
            "other" => Ok(Self::Other),
            other => Err(HentaiError::validation(format!("未知创作平台: {other}"))),
        }
    }

    #[must_use]
    pub fn is_creative(self) -> bool {
        !matches!(self, Self::Other)
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthorLinkDto {
    pub id: i64,
    pub platform: AuthorLinkPlatform,
    pub url: String,
    pub sort_key: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthorFacetCountDto {
    pub name: String,
    pub attachment_count: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthorTopComicDto {
    pub comic_id: String,
    pub title: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthorDetailDto {
    pub identity: AuthorIdentity,
    pub links: Vec<AuthorLinkDto>,
    pub tags: Vec<AuthorFacetCountDto>,
    pub parodies: Vec<AuthorFacetCountDto>,
    pub characters: Vec<AuthorFacetCountDto>,
    pub top_comics: Vec<AuthorTopComicDto>,
    pub comic_count: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthorImageSource {
    UserUploaded,
    None,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthorImageRef {
    pub avatar_source: AuthorImageSource,
    pub background_source: AuthorImageSource,
}

/// Lists all authors.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_all_authors() -> Result<Vec<AuthorIdentity>, HentaiError> {
    let db = connection()?;
    list_all_authors_on(&db).await
}

async fn list_all_authors_on<C: ConnectionTrait>(
    db: &C,
) -> Result<Vec<AuthorIdentity>, HentaiError> {
    let rows = Authors::find()
        .order_by_asc(authors::Column::Name)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let verified_ids = verified_author_ids(db).await?;
    Ok(rows
        .into_iter()
        .map(|r| AuthorIdentity {
            id: r.id,
            name: r.name,
            verified: verified_ids.contains(&r.id),
        })
        .collect())
}

/// Counts all authors.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn count_all_authors() -> Result<i64, HentaiError> {
    let db = connection()?;
    Authors::find()
        .count(&db)
        .await
        .map_err(|e| map_db_err(&e))
        .map(u64::cast_signed)
}

/// Fetches a page of authors.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_authors_page(
    limit: i32,
    offset: i32,
) -> Result<Vec<AuthorIdentity>, HentaiError> {
    let db = connection()?;
    let rows = Authors::find()
        .order_by_asc(authors::Column::Name)
        .limit(u64::try_from(limit.max(0)).unwrap_or(0))
        .offset(u64::try_from(offset.max(0)).unwrap_or(0))
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let verified_ids = verified_author_ids(&db).await?;
    Ok(rows
        .into_iter()
        .map(|r| AuthorIdentity {
            id: r.id,
            name: r.name,
            verified: verified_ids.contains(&r.id),
        })
        .collect())
}

/// Paged Author identity list (Author management grid).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PagedAuthorIdentitiesDto {
    pub items: Vec<AuthorIdentity>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

/// Fetches the authors page result.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_authors_page_result(
    request: crate::comic::PageRequestDto,
) -> Result<PagedAuthorIdentitiesDto, HentaiError> {
    use crate::comic::pagination::paginate;

    let total = count_all_authors().await?;
    let window = paginate(&request, total).clamped();
    if total <= 0 {
        return Ok(PagedAuthorIdentitiesDto {
            items: vec![],
            total_count: 0,
            page: 1,
            page_size: window.page_size,
        });
    }
    let items =
        fetch_authors_page(window.page_size, crate::util::i64_to_i32(window.offset)).await?;
    Ok(PagedAuthorIdentitiesDto {
        items,
        total_count: total,
        page: window.page,
        page_size: window.page_size,
    })
}

/// Paged Author display names (Named facet management tab).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PagedAuthorNamesDto {
    pub items: Vec<String>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

/// Fetches the author names page result.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_author_names_page_result(
    request: crate::comic::PageRequestDto,
) -> Result<PagedAuthorNamesDto, HentaiError> {
    use crate::comic::pagination::paginate;

    let total = count_all_authors().await?;
    let window = paginate(&request, total).clamped();
    if total <= 0 {
        return Ok(PagedAuthorNamesDto {
            items: vec![],
            total_count: 0,
            page: 1,
            page_size: window.page_size,
        });
    }
    let items =
        fetch_author_name_page(window.page_size, crate::util::i64_to_i32(window.offset)).await?;
    Ok(PagedAuthorNamesDto {
        items,
        total_count: total,
        page: window.page,
        page_size: window.page_size,
    })
}

/// Adds the author.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn add_author(name: &str) -> Result<AuthorIdentity, HentaiError> {
    let trimmed = validate_author_name(name)?;
    let db = connection()?;
    let id = ensure_author_id(&db, &trimmed).await?;
    crate::revision::notify_committed();
    Ok(AuthorIdentity {
        id,
        name: trimmed,
        verified: false,
    })
}

/// Deletes the authors by names.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_authors_by_names(names: Vec<String>) -> Result<(), HentaiError> {
    if names.is_empty() {
        return Ok(());
    }
    with_library_write(|| delete_authors_by_names_locked(names)).await
}

/// [`delete_authors_by_names`] body for callers that already hold the library write
/// lock (ADR-0026). One transaction covers author links, comic links and the authors.
pub(crate) async fn delete_authors_by_names_locked(names: Vec<String>) -> Result<(), HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let ids = author_ids_for_names(&txn, &names).await?;
    delete_authors_by_ids(&txn, &ids).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

/// Deletes the authors by IDs.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_authors_by_ids<C: ConnectionTrait>(
    db: &C,
    ids: &[i64],
) -> Result<(), HentaiError> {
    if ids.is_empty() {
        return Ok(());
    }
    let placeholders = std::iter::repeat_n("?", ids.len())
        .collect::<Vec<_>>()
        .join(", ");
    let values: Vec<Value> = ids.iter().copied().map(Value::from).collect();
    let affected = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT DISTINCT comic_id FROM comic_authors WHERE author_id IN ({placeholders})"
            ),
            values.clone(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .into_iter()
        .map(|row| row.try_get("", "comic_id").map_err(|e| map_db_err(&e)))
        .collect::<Result<Vec<String>, _>>()?;
    let captured = crate::resource_metadata::capture_affected_in(db, affected.clone()).await?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM author_image_thumbnails WHERE author_id IN ({placeholders})"),
        values.clone(),
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM author_links WHERE author_id IN ({placeholders})"),
        values.clone(),
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM comic_authors WHERE author_id IN ({placeholders})"),
        values.clone(),
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM authors WHERE id IN ({placeholders})"),
        values,
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    if let Ok(cache) = ImageCache::app() {
        for id in ids {
            let _ = cache.invalidate_author(*id);
        }
    }
    crate::resource_metadata::record_affected_in(db, captured).await?;
    crate::search::refresh_search_docs_for_comic_ids(db, &affected).await?;
    Ok(())
}

/// Renames the author.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn rename_author(old_name: &str, new_name: &str) -> Result<(), HentaiError> {
    with_library_write(|| rename_author_locked(old_name, new_name)).await
}

/// Rename the selected Author by stable identity, preserving links and Comic attachments.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn rename_author_identity(author_id: i64, new_name: &str) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        ensure_author_exists(&txn, author_id).await?;
        rename_author_by_id(&txn, author_id, new_name).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// [`rename_author`] body for callers that already hold the library write lock (ADR-0026).
pub(crate) async fn rename_author_locked(
    old_name: &str,
    new_name: &str,
) -> Result<(), HentaiError> {
    let new_name = validate_author_name(new_name)?;
    let db = connection()?;
    let Some(id) = find_author_id_by_name(&db, old_name).await? else {
        return Err(HentaiError::validation(format!("作者不存在: {old_name}")));
    };
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let result = rename_author_by_id(&txn, id, &new_name).await;
    if result.is_ok() {
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
    }
    result
}

/// Renames the author by ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn rename_author_by_id<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
    new_name: &str,
) -> Result<(), HentaiError> {
    let new_name = validate_author_name(new_name)?;
    let existing = find_author_id_by_name(db, &new_name).await?;
    if let Some(existing) = existing {
        if existing != author_id {
            return Err(HentaiError::validation(format!(
                "作者显示名已存在: {new_name}"
            )));
        }
    }
    let affected = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT comic_id FROM comic_authors WHERE author_id = ?",
            [author_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .into_iter()
        .map(|row| row.try_get("", "comic_id").map_err(|e| map_db_err(&e)))
        .collect::<Result<Vec<String>, _>>()?;
    let captured = crate::resource_metadata::capture_affected_in(db, affected.clone()).await?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "UPDATE authors SET name = ? WHERE id = ?",
        [Value::from(new_name), Value::from(author_id)],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    crate::resource_metadata::record_affected_in(db, captured).await?;
    crate::search::refresh_search_docs_for_comic_ids(db, &affected).await?;
    Ok(())
}

/// Watches for author changes.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn watch_authors(
    mut emit: impl FnMut(Vec<AuthorIdentity>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let mut changes = crate::revision::subscribe();
    emit(list_all_authors().await?)?;
    while changes.changed().await.is_ok() {
        emit(list_all_authors().await?)?;
    }
    Ok(())
}

/// Replaces the comic authors.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn replace_comic_authors<C: ConnectionTrait>(
    db: &C,
    comic_id: &str,
    author_names: &[String],
) -> Result<(), HentaiError> {
    replace_owner_authors(db, "comic_authors", "comic_id", comic_id, author_names).await
}

/// Replace Comic associations by existing Author identities, without creating or
/// renaming Authors. The Comic aggregate owns the surrounding transaction/locks.
/// # Errors
/// Rejects missing Author IDs or database failures.
pub async fn replace_comic_author_ids<C: ConnectionTrait>(
    db: &C,
    comic_id: &str,
    author_ids: &[i64],
) -> Result<(), HentaiError> {
    let ids = author_ids
        .iter()
        .copied()
        .collect::<std::collections::BTreeSet<_>>();
    for id in &ids {
        if db
            .query_one(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "SELECT id FROM authors WHERE id=?",
                [Value::from(*id)],
            ))
            .await
            .map_err(|e| map_db_err(&e))?
            .is_none()
        {
            return Err(HentaiError::validation("Author not found"));
        }
    }
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "DELETE FROM comic_authors WHERE comic_id=?",
        [Value::from(comic_id.to_string())],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    for id in ids {
        db.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "INSERT INTO comic_authors(comic_id,author_id) VALUES(?,?)",
            [Value::from(comic_id.to_string()), Value::from(id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Replace-all Author bindings of one Image set on the global `authors` dictionary.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn replace_image_set_authors<C: ConnectionTrait>(
    db: &C,
    image_set_id: &str,
    author_names: &[String],
) -> Result<(), HentaiError> {
    replace_owner_authors(
        db,
        "image_set_authors",
        "image_set_id",
        image_set_id,
        author_names,
    )
    .await
}

async fn replace_owner_authors<C: ConnectionTrait>(
    db: &C,
    junction: &str,
    owner_col: &str,
    owner_id: &str,
    author_names: &[String],
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM {junction} WHERE {owner_col} = ? AND author_id NOT IN (SELECT id FROM authors WHERE name IN (SELECT value FROM json_each(?)))"),
        [Value::from(owner_id.to_string()),serde_json::json!(crate::metadata_lock::normalize_names(author_names)).to_string().into()],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;

    for name in crate::metadata_lock::normalize_names(author_names) {
        let id = ensure_author_id(db, &name).await?;
        db.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!("INSERT INTO {junction} ({owner_col}, author_id) VALUES (?, ?) ON CONFLICT DO NOTHING"),
            [Value::from(owner_id.to_string()), Value::from(id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}

/// Author display names bound to one Image set (name ASC).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn load_image_set_author_names<C: ConnectionTrait>(
    db: &C,
    image_set_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT a.name FROM image_set_authors j \
             INNER JOIN authors a ON a.id = j.author_id \
             WHERE j.image_set_id = ? ORDER BY a.name ASC",
            [Value::from(image_set_id.to_string())],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter().map(|row| string_column(&row, 0)).collect()
}

/// Loads the author names for comics.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn load_author_names_for_comics<C: ConnectionTrait>(
    db: &C,
    comic_ids: &[String],
) -> Result<std::collections::HashMap<String, Vec<String>>, HentaiError> {
    Ok(load_comic_authors_for_comics(db, comic_ids)
        .await?
        .into_iter()
        .map(|(comic_id, authors)| {
            (
                comic_id,
                authors.into_iter().map(|a| a.name).collect::<Vec<String>>(),
            )
        })
        .collect())
}

/// 读路径专用：Comic 附着的 Author 引用投影（`id` + 显示名，ADR-0024）。
///
/// 写路径仍用 [`load_author_names_for_comics`]（用户输入的是名字，需 upsert 成 id）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn load_comic_authors_for_comics<C: ConnectionTrait>(
    db: &C,
    comic_ids: &[String],
) -> Result<std::collections::HashMap<String, Vec<ComicAuthorDto>>, HentaiError> {
    let mut map = std::collections::HashMap::new();
    if comic_ids.is_empty() {
        return Ok(map);
    }
    let placeholders = std::iter::repeat_n("?", comic_ids.len())
        .collect::<Vec<_>>()
        .join(",");
    let values: Vec<Value> = comic_ids.iter().map(|id| Value::from(id.clone())).collect();
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT ca.comic_id, a.id, a.name \
                 FROM comic_authors ca \
                 INNER JOIN authors a ON a.id = ca.author_id \
                 WHERE ca.comic_id IN ({placeholders}) \
                 ORDER BY a.name ASC"
            ),
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    for row in rows {
        let comic_id = string_column(&row, 0)?;
        let id = row
            .try_get_by_index::<i64>(1)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
        let name = string_column(&row, 2)?;
        map.entry(comic_id)
            .or_default()
            .push(ComicAuthorDto { id: Some(id), name });
    }
    Ok(map)
}

/// Lists the author links.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_author_links(author_id: i64) -> Result<Vec<AuthorLinkDto>, HentaiError> {
    let db = connection()?;
    list_author_links_on(&db, author_id).await
}

async fn list_author_links_on<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
) -> Result<Vec<AuthorLinkDto>, HentaiError> {
    let rows = AuthorLinks::find()
        .filter(author_links::Column::AuthorId.eq(author_id))
        .order_by_asc(author_links::Column::SortKey)
        .order_by_asc(author_links::Column::Id)
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(AuthorLinkDto {
                id: row.id,
                platform: AuthorLinkPlatform::parse(&row.platform)?,
                url: row.url,
                sort_key: row.sort_key,
            })
        })
        .collect()
}

/// Adds the author link.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn add_author_link(
    author_id: i64,
    platform: AuthorLinkPlatform,
    url: &str,
) -> Result<AuthorLinkDto, HentaiError> {
    let db = connection()?;
    ensure_author_exists(&db, author_id).await?;
    let link = add_author_link_on(&db, author_id, platform, url).await?;
    crate::revision::notify_committed();
    Ok(link)
}

async fn add_author_link_on<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
    platform: AuthorLinkPlatform,
    url: &str,
) -> Result<AuthorLinkDto, HentaiError> {
    let url = validate_http_url(url)?;
    let next_key = next_link_sort_key(db, author_id).await?;
    let active = author_links::ActiveModel {
        id: sea_orm::ActiveValue::default(),
        author_id: Set(author_id),
        platform: Set(platform.as_str().to_string()),
        url: Set(url.clone()),
        sort_key: Set(next_key),
        version: Set(1),
    };
    let inserted = AuthorLinks::insert(active)
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(AuthorLinkDto {
        id: inserted.last_insert_id,
        platform,
        url,
        sort_key: next_key,
    })
}

/// Updates the author link.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_author_link(
    link_id: i64,
    platform: AuthorLinkPlatform,
    url: &str,
) -> Result<(), HentaiError> {
    let url = validate_http_url(url)?;
    let db = connection()?;
    let result = db
        .execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "UPDATE author_links SET platform = ?, url = ?, \
             version = version + CASE WHEN platform != ? OR url != ? THEN 1 ELSE 0 END WHERE id = ?",
            [
                Value::from(platform.as_str().to_string()),
                Value::from(url.clone()),
                Value::from(platform.as_str().to_string()),
                Value::from(url),
                Value::from(link_id),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    if result.rows_affected() == 0 {
        return Err(HentaiError::validation("Author link 不存在"));
    }
    crate::revision::notify_committed();
    Ok(())
}

/// Deletes the author link.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_author_link(author_id: i64, link_id: i64) -> Result<(), HentaiError> {
    let db = connection()?;
    delete_author_link_on(&db, author_id, link_id).await?;
    crate::revision::notify_committed();
    Ok(())
}

async fn delete_author_link_on<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
    link_id: i64,
) -> Result<(), HentaiError> {
    let result = AuthorLinks::delete_many()
        .filter(author_links::Column::Id.eq(link_id))
        .filter(author_links::Column::AuthorId.eq(author_id))
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    if result.rows_affected == 0 {
        return Err(HentaiError::validation("Author link 不存在"));
    }
    Ok(())
}

/// Apply Author display-name rename and link add/delete in one library write + one DB transaction.
///
/// On success notifies once. Mid-command failures roll back without notification.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn apply_author_detail_edit(
    author_id: i64,
    new_name: Option<&str>,
    delete_link_ids: &[i64],
    new_links: &[(AuthorLinkPlatform, String)],
) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        ensure_author_exists(&txn, author_id).await?;
        if let Some(name) = new_name {
            rename_author_by_id(&txn, author_id, name).await?;
        }
        for link_id in delete_link_ids {
            delete_author_link_on(&txn, author_id, *link_id).await?;
        }
        for (platform, url) in new_links {
            add_author_link_on(&txn, author_id, *platform, url).await?;
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Performs the author links by name.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn merge_author_links_by_name(
    db: &impl ConnectionTrait,
    author_name: &str,
    links: &[(AuthorLinkPlatform, String)],
) -> Result<(), HentaiError> {
    let author_id = ensure_author_id(db, author_name).await?;
    let existing = list_author_links_on(db, author_id).await?;
    let mut next_key = existing.iter().map(|l| l.sort_key).max().unwrap_or(-1) + 1;
    for (platform, url) in links {
        let url = validate_http_url(url)?;
        let already = existing
            .iter()
            .any(|l| l.platform == *platform && l.url == url);
        if already {
            continue;
        }
        db.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "INSERT INTO author_links (author_id, platform, url, sort_key) \
             VALUES (?, ?, ?, ?)",
            [
                Value::from(author_id),
                Value::from(platform.as_str().to_string()),
                Value::from(url),
                Value::from(next_key),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
        next_key += 1;
    }
    Ok(())
}

/// Lists all author links for export.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_all_author_links_for_export(
    db: &impl ConnectionTrait,
) -> Result<Vec<(String, AuthorLinkDto)>, HentaiError> {
    let rows = db
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT a.name, l.id, l.platform, l.url, l.sort_key \
             FROM author_links l \
             INNER JOIN authors a ON a.id = l.author_id \
             ORDER BY a.name ASC, l.sort_key ASC, l.id ASC"
                .to_string(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut out = Vec::new();
    for row in rows {
        let name = string_column(&row, 0)?;
        let id = row
            .try_get_by_index::<i64>(1)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
        let platform = string_column(&row, 2)?;
        let url = string_column(&row, 3)?;
        let sort_key = row
            .try_get_by_index::<i64>(4)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
        out.push((
            name,
            AuthorLinkDto {
                id,
                platform: AuthorLinkPlatform::parse(&platform)?,
                url,
                sort_key,
            },
        ));
    }
    Ok(out)
}

/// Gets the author detail.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn get_author_detail(
    author_id: i64,
    show_r18: bool,
) -> Result<Option<AuthorDetailDto>, HentaiError> {
    let db = connection()?;
    let Some(row) = Authors::find_by_id(author_id)
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Ok(None);
    };
    let links = list_author_links_on(&db, author_id).await?;
    let verified = links.iter().any(|l| l.platform.is_creative());
    let visibility = rating_visibility_sql("c", "m", show_r18);
    let detail = AuthorDetailDto {
        identity: AuthorIdentity {
            id: row.id,
            name: row.name,
            verified,
        },
        links,
        tags: facet_counts_for_author(&db, author_id, "comic_tags", "tag_name", &visibility)
            .await?,
        parodies: facet_counts_for_author(
            &db,
            author_id,
            "comic_parodies",
            "parody_name",
            &visibility,
        )
        .await?,
        characters: facet_counts_for_author(
            &db,
            author_id,
            "comic_characters",
            "character_name",
            &visibility,
        )
        .await?,
        top_comics: top_comics_for_author(&db, author_id, &visibility).await?,
        comic_count: comic_count_for_author(&db, author_id, &visibility).await?,
    };
    Ok(Some(detail))
}

/// Ensures the author ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn ensure_author_id<C: ConnectionTrait>(db: &C, name: &str) -> Result<i64, HentaiError> {
    let name = validate_author_name(name)?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "INSERT OR IGNORE INTO authors (name) VALUES (?)",
        [Value::from(name.clone())],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    find_author_id_by_name(db, &name)
        .await?
        .ok_or_else(|| HentaiError::db_query_failed("author id missing after upsert", None))
}

/// Finds the author ID by name.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_author_id_by_name<C: ConnectionTrait>(
    db: &C,
    name: &str,
) -> Result<Option<i64>, HentaiError> {
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT id FROM authors WHERE name = ?",
            [Value::from(name.to_string())],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    match row {
        Some(row) => row
            .try_get_by_index::<i64>(0)
            .map(Some)
            .map_err(|e| HentaiError::db_query_failed(e.to_string(), None)),
        None => Ok(None),
    }
}

fn validate_author_name(name: &str) -> Result<String, HentaiError> {
    let trimmed = name.trim().to_string();
    if trimmed.is_empty() {
        return Err(HentaiError::validation("作者显示名不能为空"));
    }
    Ok(trimmed)
}

fn validate_http_url(url: &str) -> Result<String, HentaiError> {
    validate_author_link_url(url)
}

async fn ensure_author_exists<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
) -> Result<(), HentaiError> {
    let exists = Authors::find_by_id(author_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    if exists.is_none() {
        return Err(HentaiError::validation("作者不存在"));
    }
    Ok(())
}

async fn next_link_sort_key<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
) -> Result<i64, HentaiError> {
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT COALESCE(MAX(sort_key), -1) FROM author_links WHERE author_id = ?",
            [Value::from(author_id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let max = row
        .and_then(|r| r.try_get_by_index::<i64>(0).ok())
        .unwrap_or(-1);
    Ok(max + 1)
}

async fn verified_author_ids<C: ConnectionTrait>(db: &C) -> Result<HashSet<i64>, HentaiError> {
    let rows = db
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT DISTINCT author_id FROM author_links WHERE platform != 'other'".to_string(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut set = HashSet::new();
    for row in rows {
        set.insert(
            row.try_get_by_index::<i64>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?,
        );
    }
    Ok(set)
}

async fn author_ids_for_names<C: ConnectionTrait>(
    db: &C,
    names: &[String],
) -> Result<Vec<i64>, HentaiError> {
    let mut ids = Vec::new();
    for name in names {
        if let Some(id) = find_author_id_by_name(db, name).await? {
            ids.push(id);
        }
    }
    Ok(ids)
}

fn rating_visibility_sql(comic_alias: &str, meta_alias: &str, show_r18: bool) -> String {
    let visible = visible_comic_sql(comic_alias);
    if show_r18 {
        visible
    } else {
        format!("{visible} AND {meta_alias}.content_rating != 'r18'")
    }
}

async fn facet_counts_for_author<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
    junction: &str,
    name_col: &str,
    visibility_sql: &str,
) -> Result<Vec<AuthorFacetCountDto>, HentaiError> {
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT j.{name_col} AS name, COUNT(*) AS n \
                 FROM comic_authors ca \
                 INNER JOIN comics c ON c.comic_id = ca.comic_id \
                 INNER JOIN comic_meta m ON m.comic_id = c.comic_id \
                 INNER JOIN {junction} j ON j.comic_id = c.comic_id \
                 WHERE ca.author_id = ? AND {visibility_sql} \
                 GROUP BY j.{name_col} \
                 ORDER BY n DESC, j.{name_col} ASC"
            ),
            [Value::from(author_id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(AuthorFacetCountDto {
                name: string_column(&row, 0)?,
                attachment_count: row
                    .try_get_by_index::<i64>(1)
                    .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?,
            })
        })
        .collect()
}

async fn top_comics_for_author<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
    visibility_sql: &str,
) -> Result<Vec<AuthorTopComicDto>, HentaiError> {
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT c.comic_id, m.title \
                 FROM comic_authors ca \
                 INNER JOIN comics c ON c.comic_id = ca.comic_id \
                 INNER JOIN comic_meta m ON m.comic_id = c.comic_id \
                 WHERE ca.author_id = ? AND {visibility_sql} \
                 ORDER BY m.title_sort_key ASC, c.comic_id ASC \
                 LIMIT 5"
            ),
            [Value::from(author_id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(AuthorTopComicDto {
                comic_id: string_column(&row, 0)?,
                title: string_column(&row, 1)?,
            })
        })
        .collect()
}

async fn comic_count_for_author<C: ConnectionTrait>(
    db: &C,
    author_id: i64,
    visibility_sql: &str,
) -> Result<i64, HentaiError> {
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT COUNT(*) \
                 FROM comic_authors ca \
                 INNER JOIN comics c ON c.comic_id = ca.comic_id \
                 INNER JOIN comic_meta m ON m.comic_id = c.comic_id \
                 WHERE ca.author_id = ? AND {visibility_sql}"
            ),
            [Value::from(author_id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row
        .and_then(|r| r.try_get_by_index::<i64>(0).ok())
        .unwrap_or(0))
}

#[must_use]
pub fn author_attachment_count_sql() -> String {
    format!(
        "SELECT (SELECT COUNT(*) FROM comic_authors j WHERE j.author_id = \
         (SELECT id FROM authors WHERE name = ?1) AND {}) + (SELECT COUNT(*) FROM series_authors WHERE author_id=(SELECT id FROM authors WHERE name=?1))",
        visible_comic_id_sql("j.comic_id")
    )
}

/// Author 显示名列表（name ASC）；与名字字典类 facet 的管理列表口径一致。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_all_author_names() -> Result<Vec<String>, HentaiError> {
    let db = connection()?;
    let rows = db
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT name FROM authors ORDER BY name ASC".to_string(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter().map(|row| string_column(&row, 0)).collect()
}

/// Fetches a page of author name.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn fetch_author_name_page(limit: i32, offset: i32) -> Result<Vec<String>, HentaiError> {
    let db = connection()?;
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT name FROM authors ORDER BY name ASC LIMIT ? OFFSET ?",
            [Value::Int(Some(limit)), Value::Int(Some(offset))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter().map(|row| string_column(&row, 0)).collect()
}

/// 当前 Library 内已附着的 Author 显示名（去重，name ASC）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_distinct_author_names(
    library_id: Option<String>,
) -> Result<Vec<String>, HentaiError> {
    let Some(library_id) = crate::library::resolve_browse_library_id(library_id).await? else {
        return Ok(Vec::new());
    };
    let db = connection()?;
    let visible = visible_comic_sql("c");
    let sql = format!(
        "SELECT DISTINCT a.name AS name          FROM comic_authors j          INNER JOIN authors a ON a.id = j.author_id          INNER JOIN comics c ON c.comic_id = j.comic_id          WHERE c.library_id = ? AND {visible}          ORDER BY a.name COLLATE NOCASE"
    );
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            sql,
            [Value::String(Some(Box::new(library_id)))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter().map(|row| string_column(&row, 0)).collect()
}

/// Comic metadata form 候选：显示名 + 全库可见附着计数（count DESC, name ASC）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_author_names_for_form() -> Result<Vec<NamedFacetFormEntry>, HentaiError> {
    let db = connection()?;
    let visible = visible_comic_id_sql("j.comic_id");
    let sql = format!(
        "SELECT d.name AS name, COUNT(j.author_id) + (SELECT COUNT(*) FROM series_authors WHERE author_id=d.id) AS attachment_count FROM authors d LEFT JOIN comic_authors j ON j.author_id = d.id AND {visible} GROUP BY d.id, d.name ORDER BY attachment_count DESC, d.name ASC"
    );
    let rows = db
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            sql,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            let name = string_column(&row, 0)?;
            let attachment_count = row
                .try_get_by_index::<i64>(1)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))?;
            Ok(NamedFacetFormEntry {
                name,
                attachment_count,
            })
        })
        .collect()
}

/// 按显示名统计 Author 的全库可见附着数（稳定 id 计数）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn count_author_attachments(name: &str) -> Result<i64, HentaiError> {
    let db = connection()?;
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            author_attachment_count_sql(),
            [Value::String(Some(Box::new(name.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .next()
        .ok_or_else(|| HentaiError::db_query_failed("count row missing".to_string(), None))
        .and_then(|row| {
            row.try_get_by_index::<i64>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
}

/// Author 不提供合并（稳定身份的合并另开 issue）；名字字典入口对 Author 返回此错误。
#[must_use]
pub fn author_merge_unsupported_error() -> HentaiError {
    HentaiError::validation("作者暂不支持合并")
}

/// Author 合并入口：与名字字典合并相同，先取库写锁（忙则返回忙错误），再返回不支持错误。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn reject_author_merge() -> Result<(), HentaiError> {
    with_library_write(|| async { Err(author_merge_unsupported_error()) }).await
}

/// 读取结果行的第 `index` 列为 `String`；读取失败统一映射为 `db_query_failed`。
fn string_column(row: &QueryResult, index: usize) -> Result<String, HentaiError> {
    row.try_get_by_index::<String>(index)
        .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
}

/// 数据备份导出：未被任何 Comic 附着的 Author 显示名（name COLLATE NOCASE ASC）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_orphan_author_names<C: ConnectionTrait>(
    db: &C,
) -> Result<Vec<String>, HentaiError> {
    let rows = db
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT d.name FROM authors d WHERE NOT EXISTS (SELECT 1 FROM comic_authors j WHERE j.author_id = d.id) AND NOT EXISTS (SELECT 1 FROM series_authors WHERE author_id=d.id) ORDER BY d.name COLLATE NOCASE ASC"
                .to_string(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter().map(|row| string_column(&row, 0)).collect()
}

/// 数据备份导入：统计会新增的 Author 显示名数量（与写路径相同的名字规则）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn count_new_author_names<C: ConnectionTrait>(
    db: &C,
    names: &[String],
) -> Result<u32, HentaiError> {
    let unique = crate::metadata_lock::normalize_names(names);
    if unique.is_empty() {
        return Ok(0);
    }
    let rows = db
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT name FROM authors".to_string(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let existing: HashSet<String> = rows
        .into_iter()
        .filter_map(|row| row.try_get_by_index::<String>(0).ok())
        .collect();
    Ok(crate::util::usize_to_u32(
        unique
            .into_iter()
            .filter(|name| !existing.contains(name))
            .count(),
    ))
}

/// 数据备份导入：按显示名 upsert Author（跳过空白名）。
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn upsert_author_names<C: ConnectionTrait>(
    db: &C,
    names: &[String],
) -> Result<(), HentaiError> {
    for name in names {
        let trimmed = name.trim();
        if trimmed.is_empty() {
            continue;
        }
        db.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "INSERT OR IGNORE INTO authors (name) VALUES (?)",
            [Value::String(Some(Box::new(trimmed.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}
