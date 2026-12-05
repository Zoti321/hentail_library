//! Library CRUD and sidebar layout.

use std::collections::HashSet;

use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, EntityTrait, QueryFilter, QueryOrder, Set,
    Statement, TransactionTrait,
};

use crate::comic::{delete_comics_side_effects, now_ms};
use crate::db::{connection, map_db_err};
use crate::entity::{libraries, prelude::*};
use crate::error::HentaiError;
use crate::library_write::with_library_write;
use crate::sync::resource_format_category::ResourceFormatCategory;

use super::dto::{
    is_image_set_catalog, library_id_from_root, library_name_from_root,
    library_name_from_webdav_root, model_to_dto, serialize_resource_format_categories, LibraryDto,
    LibrarySidebarPlacement, ScanInterval, CATALOG_KIND_COMIC, CATALOG_KIND_IMAGE_SET,
    DEFAULT_RESOURCE_FORMAT_CATEGORIES, KIND_LOCAL, KIND_REMOTE,
    REMOTE_DEFAULT_RESOURCE_FORMAT_CATEGORIES,
};
use super::local_root_update::ensure_local_root_not_nested;
use super::webdav_root::{library_id_from_webdav_root, normalize_webdav_root};

pub(crate) fn resolve_library_name(explicit: Option<&str>, derived: String) -> String {
    explicit
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map_or(derived, str::to_string)
}

/// Lists the libraries.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_libraries() -> Result<Vec<LibraryDto>, HentaiError> {
    let db = connection()?;
    let rows = Libraries::find()
        .order_by_desc(libraries::Column::Pinned)
        .order_by_asc(libraries::Column::SidebarOrder)
        .order_by_asc(libraries::Column::RootPath)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(rows.into_iter().map(model_to_dto).collect())
}

pub(crate) fn next_pinned_sidebar_order(libs: &[LibraryDto]) -> i32 {
    libs.iter()
        .filter(|lib| lib.pinned)
        .map(|lib| lib.sidebar_order)
        .max()
        .map_or(0, |max| max + 1)
}

/// Replace every Library's pin group and Library sidebar order.
///
/// [placements] must contain each existing Library exactly once.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_library_sidebar_layout(
    placements: Vec<LibrarySidebarPlacement>,
) -> Result<Vec<LibraryDto>, HentaiError> {
    let existing = list_libraries().await?;
    let existing_ids: HashSet<&str> = existing.iter().map(|l| l.library_id.as_str()).collect();
    let mut seen = HashSet::<String>::new();
    for placement in &placements {
        let id = placement.library_id.trim();
        if id.is_empty() {
            return Err(HentaiError::validation("library_id 不能为空"));
        }
        if !existing_ids.contains(id) {
            return Err(HentaiError::validation(format!("Library 不存在: {id}")));
        }
        if !seen.insert(id.to_string()) {
            return Err(HentaiError::validation("Library sidebar 布局含重复库"));
        }
    }
    if seen.len() != existing.len() {
        return Err(HentaiError::validation(
            "Library sidebar 布局必须包含全部 Library",
        ));
    }

    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    for placement in &placements {
        txn.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "UPDATE libraries SET pinned = ?, sidebar_order = ? WHERE library_id = ?",
            [
                sea_orm::Value::Int(Some(i32::from(placement.pinned))),
                sea_orm::Value::Int(Some(placement.sidebar_order)),
                sea_orm::Value::String(Some(Box::new(placement.library_id.trim().to_string()))),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    list_libraries().await
}

/// Creates the local library.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn create_local_library(
    root_path: &str,
    name: Option<&str>,
) -> Result<LibraryDto, HentaiError> {
    create_local_library_with_catalog(root_path, name, CATALOG_KIND_COMIC).await
}

/// Create a Local Image set library. Catalog kind is immutable afterwards.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn create_image_set_local_library(
    root_path: &str,
    name: Option<&str>,
) -> Result<LibraryDto, HentaiError> {
    create_local_library_with_catalog(root_path, name, CATALOG_KIND_IMAGE_SET).await
}

async fn create_local_library_with_catalog(
    root_path: &str,
    name: Option<&str>,
    catalog_kind: &str,
) -> Result<LibraryDto, HentaiError> {
    let root = root_path.trim();
    if root.is_empty() {
        return Err(HentaiError::validation("Library root 不能为空"));
    }
    let db = connection()?;
    let library_id = library_id_from_root(root);
    if let Some(existing) = Libraries::find_by_id(library_id.clone())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    {
        return existing_local_or_conflict(existing, catalog_kind);
    }
    // Also treat same root_path as idempotent (different normalization edge cases).
    if let Some(existing) = Libraries::find()
        .filter(libraries::Column::RootPath.eq(root))
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    {
        return existing_local_or_conflict(existing, catalog_kind);
    }

    let existing_libs = list_libraries().await?;
    ensure_local_root_not_nested(root, None, &existing_libs)?;

    let sidebar_order = next_pinned_sidebar_order(&existing_libs);
    let is_image_set = is_image_set_catalog(catalog_kind);
    let format_categories = if is_image_set {
        Vec::new()
    } else {
        DEFAULT_RESOURCE_FORMAT_CATEGORIES.to_vec()
    };
    let dto = LibraryDto {
        library_id: library_id.clone(),
        kind: KIND_LOCAL.to_string(),
        catalog_kind: catalog_kind.to_string(),
        root_path: root.to_string(),
        name: resolve_library_name(name, library_name_from_root(root)),
        enabled_resource_format_categories: format_categories,
        created_at: now_ms(),
        username: String::new(),
        allow_http: false,
        scan_on_startup: false,
        scan_interval: ScanInterval::Disabled,
        pinned: true,
        sidebar_order,
    };
    let active = libraries::ActiveModel {
        library_id: Set(dto.library_id.clone()),
        kind: Set(dto.kind.clone()),
        catalog_kind: Set(dto.catalog_kind.clone()),
        root_path: Set(dto.root_path.clone()),
        name: Set(dto.name.clone()),
        enabled_resource_format_categories: Set(serialize_resource_format_categories(
            &dto.enabled_resource_format_categories,
        )),
        created_at: Set(dto.created_at),
        username: Set(String::new()),
        allow_http: Set(0),
        scan_on_startup: Set(0),
        scan_interval: Set(ScanInterval::Disabled.as_str().to_string()),
        pinned: Set(1),
        sidebar_order: Set(sidebar_order),
        last_successful_sync_at: Set(None),
        last_sync_error: Set(None),
        image_set_resource_mutation: Set(0),
        image_set_managed_layout: Set(0),
    };
    Libraries::insert(active)
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(dto)
}

fn existing_local_or_conflict(
    existing: libraries::Model,
    requested_catalog_kind: &str,
) -> Result<LibraryDto, HentaiError> {
    let dto = model_to_dto(existing);
    if dto.catalog_kind != requested_catalog_kind {
        return Err(HentaiError::validation(
            "Library root 已被其他 catalog kind 的 Library 使用",
        ));
    }
    Ok(dto)
}

/// Creates the remote library.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn create_remote_library(
    root_url: &str,
    username: &str,
    allow_http: bool,
    name: Option<&str>,
) -> Result<LibraryDto, HentaiError> {
    let root = normalize_webdav_root(root_url, allow_http)?;
    let user = username.trim().to_string();
    let db = connection()?;
    let library_id = library_id_from_webdav_root(&root);

    if let Some(existing) = Libraries::find_by_id(library_id.clone())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    {
        return update_existing_remote(existing, &root, &user, allow_http).await;
    }
    if let Some(existing) = Libraries::find()
        .filter(libraries::Column::RootPath.eq(root.clone()))
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    {
        return update_existing_remote(existing, &root, &user, allow_http).await;
    }

    let existing_libs = list_libraries().await?;
    let sidebar_order = next_pinned_sidebar_order(&existing_libs);
    let dto = LibraryDto {
        library_id: library_id.clone(),
        kind: KIND_REMOTE.to_string(),
        catalog_kind: CATALOG_KIND_COMIC.to_string(),
        root_path: root.clone(),
        name: resolve_library_name(name, library_name_from_webdav_root(&root)),
        enabled_resource_format_categories: REMOTE_DEFAULT_RESOURCE_FORMAT_CATEGORIES.to_vec(),
        created_at: now_ms(),
        username: user.clone(),
        allow_http,
        scan_on_startup: false,
        scan_interval: ScanInterval::Disabled,
        pinned: true,
        sidebar_order,
    };
    let active = libraries::ActiveModel {
        library_id: Set(dto.library_id.clone()),
        kind: Set(dto.kind.clone()),
        catalog_kind: Set(dto.catalog_kind.clone()),
        root_path: Set(dto.root_path.clone()),
        name: Set(dto.name.clone()),
        enabled_resource_format_categories: Set(serialize_resource_format_categories(
            &dto.enabled_resource_format_categories,
        )),
        created_at: Set(dto.created_at),
        username: Set(user),
        allow_http: Set(i32::from(allow_http)),
        scan_on_startup: Set(0),
        scan_interval: Set(ScanInterval::Disabled.as_str().to_string()),
        pinned: Set(1),
        sidebar_order: Set(sidebar_order),
        last_successful_sync_at: Set(None),
        last_sync_error: Set(None),
        image_set_resource_mutation: Set(0),
        image_set_managed_layout: Set(0),
    };
    Libraries::insert(active)
        .exec(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(dto)
}

/// Updates the remote library.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_remote_library(
    library_id: &str,
    root_url: &str,
    username: &str,
    allow_http: bool,
) -> Result<LibraryDto, HentaiError> {
    let id = library_id.trim();
    if id.is_empty() {
        return Err(HentaiError::validation("library_id 不能为空"));
    }
    let root = normalize_webdav_root(root_url, allow_http)?;
    let user = username.trim().to_string();
    let db = connection()?;
    let Some(model) = Libraries::find_by_id(id.to_string())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Err(HentaiError::validation(format!("Library 不存在: {id}")));
    };
    if model.kind != KIND_REMOTE {
        return Err(HentaiError::validation(
            "仅 Remote library 可更新 WebDAV 根",
        ));
    }

    // Prevent colliding with another library's root_path.
    if let Some(other) = Libraries::find()
        .filter(libraries::Column::RootPath.eq(root.clone()))
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    {
        if other.library_id != id {
            return Err(HentaiError::validation("WebDAV 根已被其他 Library 使用"));
        }
    }

    super::remote_root_update::update_remote_library_root(model, &root, &user, allow_http).await
}

/// Idempotent create path: update credentials/root without Path migration intent.
pub(crate) async fn update_existing_remote(
    model: libraries::Model,
    root: &str,
    username: &str,
    allow_http: bool,
) -> Result<LibraryDto, HentaiError> {
    if model.kind != KIND_REMOTE {
        return Err(HentaiError::validation(
            "仅 Remote library 可更新 WebDAV 根",
        ));
    }
    // Same root + credential refresh: no remapping. Root change on create-idempotent
    // still goes through remapping when the caller uses update_remote_library.
    let old_root = model.root_path.clone();
    if normalize_webdav_comparable(&old_root) != normalize_webdav_comparable(root) {
        return super::remote_root_update::update_remote_library_root(
            model, root, username, allow_http,
        )
        .await;
    }
    let db = connection()?;
    let mut active: libraries::ActiveModel = model.into();
    active.root_path = Set(root.to_string());
    active.username = Set(username.to_string());
    active.allow_http = Set(i32::from(allow_http));
    let updated = active.update(&db).await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(model_to_dto(updated))
}

fn normalize_webdav_comparable(root: &str) -> String {
    root.trim().trim_end_matches('/').to_ascii_lowercase()
}

/// Deletes the library.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn delete_library(library_id: &str) -> Result<(), HentaiError> {
    let id = library_id.trim();
    if id.is_empty() {
        return Err(HentaiError::validation("library_id 不能为空"));
    }
    with_library_write(|| delete_library_locked(id)).await
}

async fn delete_library_locked(id: &str) -> Result<(), HentaiError> {
    let db = connection()?;
    let existing = Libraries::find_by_id(id.to_string())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    if existing.is_none() {
        return Ok(());
    }

    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    crate::probe::delete_snapshots_for_library(&txn, id).await?;
    let comic_ids = load_comic_ids_for_library(&txn, id).await?;
    delete_comics_side_effects(&txn, &comic_ids).await?;
    txn.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "DELETE FROM series WHERE library_id = ?",
        [sea_orm::Value::String(Some(Box::new(id.to_string())))],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Libraries::delete_by_id(id.to_string())
        .exec(&txn)
        .await
        .map_err(|e| map_db_err(&e))?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

/// Updates the library resource format categories.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_library_resource_format_categories(
    library_id: &str,
    groups: Vec<ResourceFormatCategory>,
) -> Result<LibraryDto, HentaiError> {
    let id = library_id.trim();
    if id.is_empty() {
        return Err(HentaiError::validation("library_id 不能为空"));
    }
    let db = connection()?;
    let Some(model) = Libraries::find_by_id(id.to_string())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Err(HentaiError::validation(format!("Library 不存在: {id}")));
    };
    if is_image_set_catalog(&model.catalog_kind) {
        return Err(HentaiError::validation(
            "Image set library 不支持 Comic 格式多选",
        ));
    }
    // Empty list is intentional (user may disable all groups until next sync).
    let mut active: libraries::ActiveModel = model.into();
    active.enabled_resource_format_categories = Set(serialize_resource_format_categories(&groups));
    let updated = active.update(&db).await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(model_to_dto(updated))
}

/// Updates the library settings.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_library_settings(
    library_id: &str,
    name: &str,
    groups: Vec<ResourceFormatCategory>,
    scan_on_startup: bool,
    scan_interval: ScanInterval,
) -> Result<LibraryDto, HentaiError> {
    let id = library_id.trim();
    if id.is_empty() {
        return Err(HentaiError::validation("library_id 不能为空"));
    }
    let trimmed_name = name.trim();
    if trimmed_name.is_empty() {
        return Err(HentaiError::validation("Library name 不能为空"));
    }
    let db = connection()?;
    let Some(model) = Libraries::find_by_id(id.to_string())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Err(HentaiError::validation(format!("Library 不存在: {id}")));
    };
    let mut active: libraries::ActiveModel = model.clone().into();
    active.name = Set(trimmed_name.to_string());
    if is_image_set_catalog(&model.catalog_kind) {
        if !groups.is_empty() {
            return Err(HentaiError::validation(
                "Image set library 不支持 Comic 格式多选",
            ));
        }
        // Keep formats empty; allow startup/interval scan like other Local libraries (#599).
        active.enabled_resource_format_categories = Set(serialize_resource_format_categories(&[]));
        active.scan_on_startup = Set(i32::from(scan_on_startup));
        active.scan_interval = Set(scan_interval.as_str().to_string());
    } else {
        active.enabled_resource_format_categories =
            Set(serialize_resource_format_categories(&groups));
        active.scan_on_startup = Set(i32::from(scan_on_startup));
        active.scan_interval = Set(scan_interval.as_str().to_string());
    }
    let updated = active.update(&db).await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(model_to_dto(updated))
}

/// Used when migrating legacy app-level `autoScan: true` onto every Library.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn set_all_libraries_scan_on_startup(enabled: bool) -> Result<(), HentaiError> {
    let db = connection()?;
    let flag = i32::from(enabled);
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "UPDATE libraries SET scan_on_startup = ?",
        [sea_orm::Value::Int(Some(flag))],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

/// Finds the library by ID.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn find_library_by_id(library_id: &str) -> Result<Option<LibraryDto>, HentaiError> {
    let db = connection()?;
    let row = Libraries::find_by_id(library_id.to_string())
        .one(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.map(model_to_dto))
}

/// Normalize browse/search scope: only an explicit non-empty library id is in scope.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn resolve_browse_library_id(
    filter_library_id: Option<String>,
) -> Result<Option<String>, HentaiError> {
    Ok(filter_library_id
        .map(|id| id.trim().to_string())
        .filter(|id| !id.is_empty()))
}

pub(crate) async fn load_comic_ids_for_library<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT comic_id FROM comics WHERE library_id = ?",
            [sea_orm::Value::String(Some(Box::new(
                library_id.to_string(),
            )))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            row.try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
        .collect()
}
