use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};

use crate::comic::now_ms;
use crate::comic::{find_comic_by_id, find_comics_by_ids};
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::library::resolve_access_for_comic;
use crate::library::{find_library_by_id, is_image_set_catalog, remote_password_for, LibraryDto};
use crate::resource::{local_access, ResourceAccess, WebDavResourceAccess};
use crate::sync::remote::normalize_remote_location_key;

use super::classify::{observe_resource, probe_root_reachable};
use super::store::replace_library_observations;
use super::types::{MediaCheckSummaryDto, ObservationUpsert};

struct ComicTarget {
    comic_id: String,
    path: String,
    resource_type: String,
    catalog_modified_ms: i64,
    catalog_size: i64,
}

struct ImageSetTarget {
    image_set_id: String,
    relative_path: String,
}

/// Explicit Media check for one Library via catalog [`ResourceAccess`].
///
/// # Errors
/// Returns validation errors for unknown or out-of-scope libraries, and DB / access failures.
pub async fn check_library_resources(
    library_id: &str,
) -> Result<MediaCheckSummaryDto, HentaiError> {
    check_library_resources_with(library_id, None).await
}

/// Explicit Media check. When `access_override` is set (tests), all Resources use it instead of catalog resolution.
///
/// # Errors
/// Returns validation errors for unknown or out-of-scope libraries, and DB / access failures.
pub async fn check_library_resources_with(
    library_id: &str,
    access_override: Option<&dyn ResourceAccess>,
) -> Result<MediaCheckSummaryDto, HentaiError> {
    let library = find_library_by_id(library_id)
        .await?
        .ok_or_else(|| HentaiError::validation("Library does not exist"))?;
    validate_analysis_scope(&library)?;
    let checked_at = now_ms();
    let root_unreachable = if let Some(access) = access_override {
        probe_root_reachable(access, &library.root_path).is_err()
    } else if library.kind == "remote" {
        remote_root_unreachable(&library)
    } else {
        probe_root_reachable(local_access(), &library.root_path).is_err()
    };
    let rows = if is_image_set_catalog(&library.catalog_kind) {
        build_image_set_observations(&library, access_override, checked_at, root_unreachable)
            .await?
    } else {
        build_comic_observations(&library, access_override, checked_at, root_unreachable).await?
    };
    let checked_count = i64::try_from(rows.len()).unwrap_or(i64::MAX);
    let last_checked_at = replace_library_observations(library_id, rows, checked_at).await?;
    Ok(MediaCheckSummaryDto {
        library_id: library_id.to_string(),
        checked_count,
        last_checked_at,
    })
}

fn validate_analysis_scope(library: &LibraryDto) -> Result<(), HentaiError> {
    if library.kind != "local" && library.kind != "remote" {
        return Err(HentaiError::validation(
            "Unsupported library kind for analysis",
        ));
    }
    if is_image_set_catalog(&library.catalog_kind) && library.kind != "local" {
        return Err(HentaiError::validation(
            "Image set analysis requires a Local library",
        ));
    }
    Ok(())
}

fn remote_root_unreachable(library: &LibraryDto) -> bool {
    let Some(password) = remote_password_for(&library.library_id).filter(|p| !p.is_empty()) else {
        return true;
    };
    WebDavResourceAccess::connect(&library.root_path, &library.username, &password).is_err()
}

async fn build_comic_observations(
    library: &LibraryDto,
    access_override: Option<&dyn ResourceAccess>,
    checked_at: i64,
    root_unreachable: bool,
) -> Result<Vec<ObservationUpsert>, HentaiError> {
    let targets = load_comic_targets(&library.library_id).await?;
    let mut rows = Vec::with_capacity(targets.len());
    for target in targets {
        let resource_key = format!("comic:{}", target.comic_id);
        let path = normalize_comic_path(library, &target.path);
        if let Some(access) = access_override {
            rows.push(observe_resource(
                access,
                &path,
                &target.resource_type,
                &resource_key,
                &library.library_id,
                "comic",
                (target.catalog_modified_ms > 0).then_some(target.catalog_modified_ms),
                Some(target.catalog_size),
                checked_at,
                root_unreachable,
            ));
            continue;
        }
        let comic = find_comics_by_ids(vec![target.comic_id.clone()])
            .await?
            .into_iter()
            .next()
            .ok_or_else(|| HentaiError::validation("Comic does not exist"))?;
        let resolved = resolve_access_for_comic(&comic)?;
        rows.push(observe_resource(
            resolved.as_dyn(),
            &path,
            &target.resource_type,
            &resource_key,
            &library.library_id,
            "comic",
            (target.catalog_modified_ms > 0).then_some(target.catalog_modified_ms),
            Some(target.catalog_size),
            checked_at,
            root_unreachable,
        ));
    }
    Ok(rows)
}

fn normalize_comic_path(library: &LibraryDto, path: &str) -> String {
    if library.kind == "remote" {
        normalize_remote_location_key(path)
    } else {
        path.to_string()
    }
}

async fn load_comic_targets(library_id: &str) -> Result<Vec<ComicTarget>, HentaiError> {
    let db = connection()?;
    let rows = db
        .query_all(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            "SELECT comic_id, path, resource_type, last_updated_at, resource_size
             FROM comics WHERE library_id = ? AND deleted_at IS NULL",
            [library_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(ComicTarget {
                comic_id: row.try_get("", "comic_id").map_err(|e| map_db_err(&e))?,
                path: row.try_get("", "path").map_err(|e| map_db_err(&e))?,
                resource_type: row
                    .try_get("", "resource_type")
                    .map_err(|e| map_db_err(&e))?,
                catalog_modified_ms: row
                    .try_get("", "last_updated_at")
                    .map_err(|e| map_db_err(&e))?,
                catalog_size: row
                    .try_get("", "resource_size")
                    .map_err(|e| map_db_err(&e))?,
            })
        })
        .collect()
}

async fn build_image_set_observations(
    library: &LibraryDto,
    access_override: Option<&dyn ResourceAccess>,
    checked_at: i64,
    root_unreachable: bool,
) -> Result<Vec<ObservationUpsert>, HentaiError> {
    let access = access_override.unwrap_or_else(|| local_access());
    let targets = load_image_set_targets(&library.library_id).await?;
    let mut rows = Vec::with_capacity(targets.len());
    for target in targets {
        let resource_key = format!("image_set:{}", target.image_set_id);
        let path = image_set_access_path(&library.root_path, &target.relative_path);
        rows.push(observe_resource(
            access,
            &path,
            "dir",
            &resource_key,
            &library.library_id,
            "image_set",
            None,
            None,
            checked_at,
            root_unreachable,
        ));
    }
    Ok(rows)
}

async fn load_image_set_targets(library_id: &str) -> Result<Vec<ImageSetTarget>, HentaiError> {
    let db = connection()?;
    let rows = db
        .query_all(Statement::from_sql_and_values(
            DatabaseBackend::Sqlite,
            "SELECT image_set_id, relative_path FROM image_sets \
             WHERE library_id = ? AND deleted_at IS NULL",
            [library_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(ImageSetTarget {
                image_set_id: row
                    .try_get("", "image_set_id")
                    .map_err(|e| map_db_err(&e))?,
                relative_path: row
                    .try_get("", "relative_path")
                    .map_err(|e| map_db_err(&e))?,
            })
        })
        .collect()
}

fn image_set_access_path(root: &str, relative_path: &str) -> String {
    let root = root.trim_end_matches(['/', '\\']);
    if relative_path.is_empty() {
        root.to_string()
    } else {
        format!("{root}/{}", relative_path.replace('\\', "/"))
    }
}

/// Explicit Media check for one Comic Resource.
///
/// # Errors
/// Returns validation / trash / DB errors, or access failures while probing.
pub async fn check_one_comic(
    comic_id: &str,
) -> Result<super::types::MediaObservationDto, HentaiError> {
    check_one_comic_with(comic_id, None).await
}

/// Explicit Media check for one Comic, optionally overriding [`ResourceAccess`] (tests).
///
/// # Errors
/// Returns validation / trash / DB errors, or access failures while probing.
pub async fn check_one_comic_with(
    comic_id: &str,
    access_override: Option<&dyn ResourceAccess>,
) -> Result<super::types::MediaObservationDto, HentaiError> {
    let comic = find_comic_by_id(comic_id)
        .await?
        .ok_or_else(|| HentaiError::validation("Comic does not exist"))?;
    if crate::is_comic_trashed(comic_id).await? {
        return Err(HentaiError::comic_trashed(comic_id));
    }
    let library = find_library_by_id(&comic.library_id)
        .await?
        .ok_or_else(|| HentaiError::validation("漫画所属库不存在"))?;
    validate_analysis_scope(&library)?;
    let checked_at = now_ms();
    let path = normalize_comic_path(&library, &comic.path);
    let root_unreachable = if let Some(access) = access_override {
        probe_root_reachable(access, &library.root_path).is_err()
    } else if library.kind == "remote" {
        remote_root_unreachable(&library)
    } else {
        probe_root_reachable(local_access(), &library.root_path).is_err()
    };
    let resolved = resolve_access_for_comic(&comic)?;
    let access = access_override.unwrap_or_else(|| resolved.as_dyn());
    let row = observe_resource(
        access,
        &path,
        &comic.resource_type,
        &format!("comic:{comic_id}"),
        &library.library_id,
        "comic",
        (comic.last_updated_at > 0).then_some(comic.last_updated_at),
        Some(comic.resource_size),
        checked_at,
        root_unreachable,
    );
    super::store::upsert_single(&row).await?;
    Ok(row_to_dto(&row, Some(comic_id.to_string()), None))
}

fn row_to_dto(
    row: &ObservationUpsert,
    comic_id: Option<String>,
    image_set_id: Option<String>,
) -> super::types::MediaObservationDto {
    super::types::MediaObservationDto {
        resource_key: row.resource_key.clone(),
        library_id: row.library_id.clone(),
        resource_kind: row.resource_kind.clone(),
        comic_id,
        image_set_id,
        accessibility: row.accessibility,
        observed_modified_ms: row.observed_modified_ms,
        observed_size: row.observed_size,
        catalog_modified_ms: row.catalog_modified_ms,
        catalog_size: row.catalog_size,
        last_checked_at: row.last_checked_at,
    }
}
