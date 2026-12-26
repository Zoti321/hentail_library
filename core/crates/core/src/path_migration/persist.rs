//! Path migration 的落库实现：把配对结果 rekey 到新 Comic / Series 身份。
//!
//! 与 [`super::pairing`] 同属一个 Path migration 模块。本模块只负责数据库写入，
//! 且**不自行开启事务**——调用方（Library sync 或 Local 改根）持有事务，保证整轮写入原子。

use std::collections::HashMap;

use sea_orm::{ColumnTrait, ConnectionTrait, EntityTrait, QueryFilter, Set, Statement};

use crate::db::map_db_err;
use crate::entity::{
    comic_meta, comics, image_set_images, image_set_thumbnails, image_sets, prelude::*,
};
use crate::error::HentaiError;
use crate::series_id::series_name_from_folder_path;
use crate::util::compute_sort_key;

use super::pairing::{ComicMigration, SeriesMigrationPair};

/// rekey 时按 `comic_id` 批量重指的 Comic 子表（唯一来源）。
///
/// [`apply_comic_rekey`] 只遍历本清单。`comics` 与 `comic_meta` 由显式 re-insert
/// 处理，故列在 `COMIC_REKEY_VIA_REINSERT`。模块测试
/// `comic_child_tables_cover_all_comic_id_columns` 断言 schema 中任何带 `comic_id`
/// 列的表都有显式策略；OCR 历史身份与版本墓碑保持原 ID，见
/// `COMIC_IDENTITY_HISTORY_TABLES`。新增子表若漏登记会红灯。
const COMIC_CHILD_TABLES: &[&str] = &[
    "comic_profile",
    "resource_metadata_jobs",
    "comic_content_fingerprints",
    "comic_chips",
    "comic_chip_locks",
    "comic_authors",
    "chip_source_support",
    "author_source_support",
    "chip_source_history",
    "comic_reading_histories",
    "comic_reading_status",
    "comic_thumbnails",
    "series_items",
    "comic_collection_members",
    "comic_search_doc",
];

/// Rekey 时按 `image_set_id` 批量重指的 Image set 子表（唯一来源）。
pub const IMAGE_SET_CHILD_TABLES: &[&str] = &[
    "artworks",
    "image_set_authors",
    "image_set_chips",
    "image_set_content_fingerprints",
];

#[cfg(test)]
const IMAGE_SET_REKEY_VIA_REINSERT: &[&str] =
    &["image_sets", "image_set_images", "image_set_thumbnails"];

#[derive(Debug, Clone)]
pub(crate) struct ImageSetMigration {
    pub from_image_set_id: String,
    pub from_relative_path: String,
    pub to_set: image_sets::Model,
}

/// 带 `comic_id`、但在 rekey 时由显式 re-insert 处理（非批量 UPDATE）的表。
/// 仅守卫测试使用；生产路径不读取它。
#[cfg(test)]
const COMIC_REKEY_VIA_REINSERT: &[&str] = &["comics", "comic_meta"];

// OCR captures/decisions retain their original identity (ADR-0087). Version
// tombstones detect deletion/recreation and are maintained by database triggers.
#[cfg(test)]
const COMIC_IDENTITY_HISTORY_TABLES: &[&str] = &[
    "publication_date_attempts",
    "publication_date_decisions",
    "publication_date_versions",
];

/// 批量 rekey Comic（参与调用方事务）。
pub(crate) async fn apply_comic_rekeys<C: ConnectionTrait>(
    db: &C,
    migrations: &[ComicMigration],
) -> Result<(), HentaiError> {
    for migration in migrations {
        apply_comic_rekey(db, migration).await?;
    }
    Ok(())
}

async fn apply_comic_rekey<C: ConnectionTrait>(
    db: &C,
    migration: &ComicMigration,
) -> Result<(), HentaiError> {
    let from_id = &migration.from_comic_id;
    let comic = &migration.to_comic;
    let to_id = &comic.comic_id;
    let deleted_at = Comics::find_by_id(from_id.clone())
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .and_then(|row| row.deleted_at);

    let comic_active = comics::ActiveModel {
        comic_id: Set(to_id.clone()),
        path: Set(comic.path.clone()),
        resource_type: Set(comic.resource_type.clone()),
        resource_size: Set(comic.resource_size),
        created_at: Set(comic.created_at),
        last_updated_at: Set(comic.last_updated_at),
        library_id: Set(comic.library_id.clone()),
        deleted_at: Set(deleted_at),
    };
    Comics::insert(comic_active)
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;

    let meta_active = comic_meta::ActiveModel {
        comic_id: Set(to_id.clone()),
        title: Set(comic.title.clone()),
        title_sort_key: Set(compute_sort_key(&comic.title)),
        content_rating: Set(comic.content_rating.clone()),
        page_count: Set(comic.page_count),
        description: Set(comic.description.clone()),
        published_at: Set(comic.published_at),
        title_locked: Set(comic.locks.title),
        description_locked: Set(comic.locks.description),
        published_at_locked: Set(comic.locks.published_at),
        content_rating_locked: Set(comic.locks.content_rating),
        authors_locked: Set(comic.locks.authors),
        tags_locked: Set(comic.locks.tags),
        languages: Set(crate::comic::serialize_languages(&comic.languages)),
        languages_locked: Set(comic.locks.languages),
        parodies_locked: Set(comic.locks.parodies),
        characters_locked: Set(comic.locks.characters),
    };
    ComicMeta::insert(meta_active)
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;

    discard_new_profile(db, "comic", to_id).await?;
    for table in COMIC_CHILD_TABLES {
        rekey_comic_child_table(db, table, from_id, to_id).await?;
    }
    rekey_reference_column(db, "series_thumbnails", "source_comic_id", from_id, to_id).await?;

    Comics::delete_by_id(from_id.clone())
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// 批量 rekey Series（参与调用方事务）。
///
/// 目标 `series_id` 仍被占用时延后处理，避免迁移环；仍无法推进则跳过，
/// 交由后续 orphan / series rebuild 收尾。
pub(crate) async fn apply_series_rekeys<C: ConnectionTrait>(
    db: &C,
    migrations: &[SeriesMigrationPair],
) -> Result<(), HentaiError> {
    if migrations.is_empty() {
        return Ok(());
    }
    let mut pending: Vec<SeriesMigrationPair> = migrations.to_vec();
    while !pending.is_empty() {
        let before = pending.len();
        let mut deferred = Vec::new();
        for migration in pending {
            let target_exists = Series::find_by_id(migration.to_series_id.clone())
                .one(db)
                .await
                .map_err(|e| map_db_err(&e))?
                .is_some();
            if target_exists {
                deferred.push(migration);
                continue;
            }
            apply_series_rekey(db, &migration).await?;
        }
        pending = deferred;
        if pending.len() == before {
            // Target still occupied (cycle/conflict): skip; orphan + rebuild handles the rest.
            break;
        }
    }
    Ok(())
}

async fn apply_series_rekey<C: ConnectionTrait>(
    db: &C,
    migration: &SeriesMigrationPair,
) -> Result<(), HentaiError> {
    let from_id = &migration.from_series_id;
    let to_id = &migration.to_series_id;
    let Some(row) = Series::find_by_id(from_id.clone())
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Ok(());
    };

    let new_name = if row.name_locked {
        row.name.clone()
    } else {
        series_name_from_folder_path(&migration.to_folder_path)
    };
    let active = crate::entity::series::ActiveModel {
        series_id: Set(to_id.clone()),
        folder_path: Set(migration.to_folder_path.clone()),
        name: Set(new_name.clone()),
        name_sort_key: Set(compute_sort_key(&new_name)),
        serialization_status: Set(row.serialization_status.clone()),
        total_count: Set(row.total_count),
        name_locked: Set(row.name_locked),
        serialization_status_locked: Set(row.serialization_status_locked),
        total_count_locked: Set(row.total_count_locked),
        library_id: Set(row.library_id.clone()),
    };
    Series::insert(active)
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "UPDATE series_items SET series_id = ? WHERE series_id = ?",
        [
            sea_orm::Value::String(Some(Box::new(to_id.clone()))),
            sea_orm::Value::String(Some(Box::new(from_id.clone()))),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    discard_new_profile(db, "series", to_id).await?;
    for table in [
        "series_profile",
        "series_chips",
        "series_authors",
        "series_thumbnails",
    ] {
        rekey_reference_column(db, table, "series_id", from_id, to_id).await?;
    }
    Series::delete_by_id(from_id.clone())
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// 批量 rekey Image set（参与调用方事务）。
pub(crate) async fn apply_image_set_rekeys<C: ConnectionTrait>(
    db: &C,
    migrations: &[ImageSetMigration],
) -> Result<(), HentaiError> {
    for migration in migrations {
        apply_image_set_rekey(db, migration).await?;
    }
    Ok(())
}

async fn apply_image_set_rekey<C: ConnectionTrait>(
    db: &C,
    migration: &ImageSetMigration,
) -> Result<(), HentaiError> {
    let from_id = &migration.from_image_set_id;
    let to = &migration.to_set;
    let to_id = &to.image_set_id;
    let from_rel = &migration.from_relative_path;
    let to_rel = &to.relative_path;

    let Some(from_row) = ImageSets::find_by_id(from_id.clone())
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Ok(());
    };

    let scanned = to_rel.rsplit('/').next().unwrap_or(to_rel.as_str());
    let name =
        crate::metadata_lock::merge_scanned_text(from_row.name_locked, &from_row.name, scanned);
    let active = image_sets::ActiveModel {
        image_set_id: Set(to_id.clone()),
        library_id: Set(to.library_id.clone()),
        relative_path: Set(to_rel.clone()),
        name: Set(name),
        is_root: Set(to.is_root),
        name_locked: Set(from_row.name_locked),
        created_at: Set(from_row.created_at),
        deleted_at: Set(from_row.deleted_at),
    };
    ImageSets::insert(active)
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;

    let prior_images = ImageSetImages::find()
        .filter(image_set_images::Column::ImageSetId.eq(from_id.as_str()))
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;

    let image_id_map = reinsert_image_set_images(db, &prior_images, to, from_rel, to_rel).await?;
    rekey_image_set_thumbnail(db, from_id, to_id, &image_id_map).await?;
    crate::image_set::rekey_image_set_image_thumbs(db, &image_id_map).await?;

    for table in IMAGE_SET_CHILD_TABLES {
        rekey_image_set_child_table(db, table, from_id, to_id).await?;
    }
    for (from_image_id, to_image_id) in &image_id_map {
        rekey_reference_column(
            db,
            "artwork_pages",
            "image_set_image_id",
            from_image_id,
            to_image_id,
        )
        .await?;
    }
    rekey_reference_column(db, "unclassified_resources", "image_set_id", from_id, to_id).await?;

    for image in &prior_images {
        ImageSetImages::delete_by_id(image.image_set_image_id.clone())
            .exec(db)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    ImageSets::delete_by_id(from_id.clone())
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

async fn reinsert_image_set_images<C: ConnectionTrait>(
    db: &C,
    prior_images: &[image_set_images::Model],
    to: &image_sets::Model,
    from_rel: &str,
    to_rel: &str,
) -> Result<HashMap<String, String>, HentaiError> {
    let mut image_id_map = HashMap::new();
    for image in prior_images {
        let new_carrier = rewrite_set_path_prefix(&image.carrier_relative_path, from_rel, to_rel)?;
        let new_image_id = crate::image_set::ids::image_set_image_id(
            &to.library_id,
            &new_carrier,
            &image.member_path,
        );
        image_id_map.insert(image.image_set_image_id.clone(), new_image_id.clone());
        let row = image_set_images::ActiveModel {
            image_set_image_id: Set(new_image_id),
            library_id: Set(image.library_id.clone()),
            image_set_id: Set(to.image_set_id.clone()),
            carrier_relative_path: Set(new_carrier),
            member_path: Set(image.member_path.clone()),
            carrier_kind: Set(image.carrier_kind.clone()),
            name: Set(image.name.clone()),
            sort_order: Set(image.sort_order),
            width: Set(image.width),
            height: Set(image.height),
        };
        ImageSetImages::insert(row)
            .exec(db)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    Ok(image_id_map)
}

async fn rekey_image_set_thumbnail<C: ConnectionTrait>(
    db: &C,
    from_id: &str,
    to_id: &str,
    image_id_map: &HashMap<String, String>,
) -> Result<(), HentaiError> {
    let Some(thumb) = ImageSetThumbnails::find_by_id(from_id.to_string())
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Ok(());
    };
    let source_id = image_id_map
        .get(&thumb.source_image_set_image_id)
        .cloned()
        .unwrap_or_else(|| thumb.source_image_set_image_id.clone());
    let thumb_active = image_set_thumbnails::ActiveModel {
        image_set_id: Set(to_id.to_string()),
        thumbnail: Set(thumb.thumbnail),
        source_image_set_image_id: Set(source_id),
        source_modified_ms: Set(thumb.source_modified_ms),
        source_size: Set(thumb.source_size),
        updated_at: Set(thumb.updated_at),
    };
    ImageSetThumbnails::insert(thumb_active)
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    ImageSetThumbnails::delete_by_id(from_id.to_string())
        .exec(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(())
}

fn rewrite_set_path_prefix(
    carrier_relative_path: &str,
    from_rel: &str,
    to_rel: &str,
) -> Result<String, HentaiError> {
    if carrier_relative_path == from_rel {
        return Ok(to_rel.to_string());
    }
    let suffix = carrier_relative_path
        .strip_prefix(from_rel)
        .ok_or_else(|| HentaiError::validation("Image carrier prefix mismatch"))?;
    let suffix = suffix.strip_prefix('/').unwrap_or(suffix);
    if suffix.is_empty() {
        return Ok(to_rel.to_string());
    }
    Ok(format!("{to_rel}/{suffix}"))
}

async fn rekey_image_set_child_table<C: ConnectionTrait>(
    db: &C,
    table: &str,
    from_id: &str,
    to_id: &str,
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("UPDATE {table} SET image_set_id = ? WHERE image_set_id = ?"),
        [
            sea_orm::Value::String(Some(Box::new(to_id.to_string()))),
            sea_orm::Value::String(Some(Box::new(from_id.to_string()))),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

async fn rekey_comic_child_table<C: ConnectionTrait>(
    db: &C,
    table: &str,
    from_id: &str,
    to_id: &str,
) -> Result<(), HentaiError> {
    if table == "comic_chip_locks" {
        // Inserting the new Comic metadata already projects its built-in locks.
        // Preserve those and add custom locks before removing the old identity.
        db.execute(Statement::from_sql_and_values(sea_orm::DatabaseBackend::Sqlite,
            "INSERT OR IGNORE INTO comic_chip_locks SELECT ?,catalog_id FROM comic_chip_locks WHERE comic_id=?",
            [to_id.into(),from_id.into()])).await.map_err(|e|map_db_err(&e))?;
        db.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "DELETE FROM comic_chip_locks WHERE comic_id=?",
            [from_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
        return Ok(());
    }
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("UPDATE {table} SET comic_id = ? WHERE comic_id = ?"),
        [
            sea_orm::Value::String(Some(Box::new(to_id.to_string()))),
            sea_orm::Value::String(Some(Box::new(from_id.to_string()))),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

async fn discard_new_profile(
    db: &impl ConnectionTrait,
    kind: &str,
    id: &str,
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("DELETE FROM {kind}_profile WHERE {kind}_id=?"),
        [id.into()],
    ))
    .await
    .map_err(|err| map_db_err(&err))?;
    Ok(())
}

async fn rekey_reference_column<C: ConnectionTrait>(
    db: &C,
    table: &str,
    column: &str,
    from_id: &str,
    to_id: &str,
) -> Result<(), HentaiError> {
    db.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        format!("UPDATE {table} SET {column} = ? WHERE {column} = ?"),
        [
            sea_orm::Value::String(Some(Box::new(to_id.to_string()))),
            sea_orm::Value::String(Some(Box::new(from_id.to_string()))),
        ],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use sea_orm::Database;
    use sea_orm_migration::MigratorTrait;

    /// 迁移到最新 schema 后，列出所有带 `comic_id` 列的表。
    async fn tables_with_comic_id() -> Vec<String> {
        let db = Database::connect("sqlite::memory:")
            .await
            .expect("in-memory db");
        crate::migration::Migrator::up(&db, None)
            .await
            .expect("run migrations");
        let rows = db
            .query_all(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                "SELECT name FROM sqlite_master WHERE type = 'table'".to_string(),
            ))
            .await
            .expect("list tables");
        let mut with_comic_id = Vec::new();
        for row in rows {
            let name: String = row.try_get_by_index(0).expect("table name");
            let cols = db
                .query_all(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!("PRAGMA table_info('{name}')"),
                ))
                .await
                .expect("table_info");
            let has_comic_id = cols.iter().any(|col| {
                col.try_get_by_index::<String>(1)
                    .is_ok_and(|col_name| col_name == "comic_id")
            });
            if has_comic_id {
                with_comic_id.push(name);
            }
        }
        with_comic_id
    }

    #[tokio::test]
    #[cfg_attr(miri, ignore = "sqlite/FFI unavailable under miri")]
    async fn comic_child_tables_cover_all_comic_id_columns() {
        let with_comic_id = tables_with_comic_id().await;

        for table in COMIC_CHILD_TABLES {
            assert!(
                with_comic_id.iter().any(|t| t == table),
                "COMIC_CHILD_TABLES 中的 {table} 在 schema 中不存在或已无 comic_id 列"
            );
        }
        for table in &with_comic_id {
            let covered = COMIC_CHILD_TABLES.contains(&table.as_str())
                || COMIC_REKEY_VIA_REINSERT.contains(&table.as_str())
                || COMIC_IDENTITY_HISTORY_TABLES.contains(&table.as_str());
            assert!(
                covered,
                "表 {table} 带 comic_id 列但未声明迁移策略；请登记实时子表、显式 re-insert 或不可变历史身份"
            );
        }
    }

    async fn tables_with_image_set_id() -> Vec<String> {
        let db = Database::connect("sqlite::memory:")
            .await
            .expect("in-memory db");
        crate::migration::Migrator::up(&db, None)
            .await
            .expect("run migrations");
        let rows = db
            .query_all(Statement::from_string(
                sea_orm::DatabaseBackend::Sqlite,
                "SELECT name FROM sqlite_master WHERE type = 'table'".to_string(),
            ))
            .await
            .expect("list tables");
        let mut with_image_set_id = Vec::new();
        for row in rows {
            let name: String = row.try_get_by_index(0).expect("table name");
            let cols = db
                .query_all(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    format!("PRAGMA table_info('{name}')"),
                ))
                .await
                .expect("table_info");
            let has = cols.iter().any(|col| {
                col.try_get_by_index::<String>(1)
                    .is_ok_and(|col_name| col_name == "image_set_id")
            });
            if has {
                with_image_set_id.push(name);
            }
        }
        with_image_set_id
    }

    #[tokio::test]
    #[cfg_attr(miri, ignore = "sqlite/FFI unavailable under miri")]
    async fn image_set_child_tables_cover_all_image_set_id_columns() {
        let with_image_set_id = tables_with_image_set_id().await;
        for table in IMAGE_SET_CHILD_TABLES {
            assert!(
                with_image_set_id.iter().any(|t| t == table),
                "IMAGE_SET_CHILD_TABLES 中的 {table} 在 schema 中不存在或已无 image_set_id 列"
            );
        }
        for table in &with_image_set_id {
            let covered = IMAGE_SET_CHILD_TABLES.contains(&table.as_str())
                || IMAGE_SET_REKEY_VIA_REINSERT.contains(&table.as_str())
                || table == "unclassified_resources";
            assert!(
                covered,
                "表 {table} 带 image_set_id 列但未纳入 rekey；请加入 IMAGE_SET_CHILD_TABLES 或 IMAGE_SET_REKEY_VIA_REINSERT"
            );
        }
    }
}
