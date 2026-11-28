use sea_orm::{ConnectionTrait, DatabaseConnection, EntityTrait, Statement, Value};

use crate::comic::now_ms;
use crate::comic::visibility::{
    comic_id_not_trashed_sql, series_browsable_sql, series_has_visible_member_sql,
    visible_comic_id_sql, visible_comic_sql,
};
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::history::reading_history_retention_cutoff_ms;
use crate::library::ScanInterval;

#[derive(Debug, Clone, Default)]
pub struct HomePageCountsDto {
    pub comic_count: i32,
    pub tag_count: i32,
    pub series_count: i32,
    pub author_count: i32,
    pub library_count: i32,
}

#[derive(Debug, Clone)]
pub struct HomeContinueReadingDto {
    pub comic_id: String,
    pub title: String,
    pub last_read_time_ms: i64,
    pub page_index: Option<i32>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HomeLibraryAlertKindDto {
    RemoteUnreachable,
    SyncFailed,
    StaleSync,
}

#[derive(Debug, Clone)]
pub struct HomeLibraryAlertDto {
    pub library_id: String,
    pub display_name: String,
    pub kind: HomeLibraryAlertKindDto,
    pub last_success_at_ms: Option<i64>,
    pub last_error_message: Option<String>,
    pub stale_days: Option<i32>,
}

#[derive(Debug, Clone)]
pub struct HomeRecentlyAddedDto {
    pub comic_id: String,
    pub title: String,
    pub library_id: String,
    pub library_display_name: String,
    pub created_at_ms: i64,
}

/// 首页库列表的每库统计：可见漫画数、可浏览系列数、未分类数、上次成功同步时间。
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LibraryHomeStatDto {
    pub library_id: String,
    pub comic_count: i32,
    pub series_count: i32,
    /// Unclassified resource count (Image set libraries; 0 for Comic libraries).
    pub unclassified_count: i32,
    pub last_successful_sync_at_ms: Option<i64>,
}

fn counts_sql(exclude_r18: bool) -> String {
    let (c_comic, c_series) = if exclude_r18 {
        (
            format!(
                "SELECT COUNT(*) FROM comics c INNER JOIN comic_meta cm ON cm.comic_id = c.comic_id \
                 WHERE {} AND cm.content_rating != ?",
                visible_comic_sql("c")
            ),
            format!(
                "SELECT COUNT(*) FROM series s WHERE {} AND NOT EXISTS ( \
                 SELECT 1 FROM series_items si1 \
                 INNER JOIN comic_meta cm1 ON cm1.comic_id = si1.comic_id \
                 WHERE si1.series_id = s.series_id AND {} AND cm1.content_rating = ?)",
                series_has_visible_member_sql("s.series_id"),
                visible_comic_id_sql("si1.comic_id")
            ),
        )
    } else {
        (
            format!(
                "SELECT COUNT(*) FROM comics c WHERE {}",
                visible_comic_sql("c")
            ),
            format!(
                "SELECT COUNT(*) FROM series s WHERE {}",
                series_browsable_sql("s.series_id")
            ),
        )
    };
    format!(
        "SELECT ({c_comic}) AS c_comic, \
         (SELECT COUNT(*) FROM tags) AS c_tag, \
         ({c_series}) AS c_series, \
         (SELECT COUNT(*) FROM authors) AS c_author, \
         (SELECT COUNT(*) FROM libraries) AS c_library"
    )
}

fn continue_reading_sql(exclude_r18: bool, retention_cutoff_ms: i64) -> String {
    let (rating_join, rating_filter) = if exclude_r18 {
        (
            "INNER JOIN comic_meta cm ON cm.comic_id = h.comic_id",
            "cm.content_rating != ? AND ",
        )
    } else {
        ("", "")
    };
    format!(
        "SELECT h.last_read_time, h.comic_id, h.title, h.page_index \
         FROM comic_reading_histories h {rating_join} \
         WHERE {rating_filter}h.last_read_time >= {retention_cutoff_ms} AND {} \
         ORDER BY h.last_read_time DESC \
         LIMIT 5",
        comic_id_not_trashed_sql("h.comic_id")
    )
}

/// `count` copies of the `'r18'` bind value, or none when R18 content is shown.
fn r18_values(exclude_r18: bool, count: usize) -> Vec<Value> {
    if exclude_r18 {
        vec![Value::from("r18"); count]
    } else {
        Vec::new()
    }
}

fn recently_added_sql(exclude_r18: bool) -> String {
    let rating_filter = if exclude_r18 {
        " AND cm.content_rating != ?"
    } else {
        ""
    };
    format!(
        "SELECT c.comic_id, cm.title, c.library_id, l.name AS library_name, c.created_at \
         FROM comics c \
         INNER JOIN comic_meta cm ON cm.comic_id = c.comic_id \
         INNER JOIN libraries l ON l.library_id = c.library_id \
         WHERE {}{rating_filter} \
         ORDER BY c.created_at DESC \
         LIMIT 8",
        visible_comic_sql("c")
    )
}

/// 每库统计 SQL：两个相关子查询，R18 绑定顺序为「漫画子查询、系列子查询」。
fn library_stats_sql(exclude_r18: bool) -> String {
    let (comic_join, comic_rating, series_rating, series_visible) = if exclude_r18 {
        (
            "INNER JOIN comic_meta cm ON cm.comic_id = c.comic_id",
            " AND cm.content_rating != ?",
            format!(
                " AND NOT EXISTS ( \
                 SELECT 1 FROM series_items si1 \
                 INNER JOIN comic_meta cm1 ON cm1.comic_id = si1.comic_id \
                 WHERE si1.series_id = s.series_id AND {} AND cm1.content_rating = ?)",
                visible_comic_id_sql("si1.comic_id")
            ),
            series_has_visible_member_sql("s.series_id"),
        )
    } else {
        ("", "", String::new(), series_browsable_sql("s.series_id"))
    };
    format!(
        "SELECT l.library_id AS library_id, \
         (SELECT COUNT(*) FROM comics c {comic_join} \
          WHERE c.library_id = l.library_id AND {}{comic_rating}) AS c_comic, \
         (SELECT COUNT(*) FROM series s \
          WHERE s.library_id = l.library_id AND {series_visible}{series_rating}) AS c_series, \
         (SELECT COUNT(*) FROM unclassified_resources u \
          WHERE u.library_id = l.library_id) AS c_unclassified, \
         l.last_successful_sync_at AS last_sync \
         FROM libraries l \
         ORDER BY l.sidebar_order ASC, l.library_id ASC",
        visible_comic_sql("c")
    )
}

pub async fn watch_library_home_stats(
    exclude_r18: bool,
    mut emit: impl FnMut(Vec<LibraryHomeStatDto>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let mut changes = crate::revision::subscribe();
    emit(load_library_home_stats(&db, exclude_r18).await?)?;
    while changes.changed().await.is_ok() {
        emit(load_library_home_stats(&db, exclude_r18).await?)?;
    }
    Ok(())
}

pub async fn watch_home_page_counts(
    exclude_r18: bool,
    mut emit: impl FnMut(HomePageCountsDto) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let mut changes = crate::revision::subscribe();
    emit(load_counts(&db, exclude_r18).await?)?;
    while changes.changed().await.is_ok() {
        emit(load_counts(&db, exclude_r18).await?)?;
    }
    Ok(())
}

pub async fn watch_continue_reading_top5(
    exclude_r18: bool,
    mut emit: impl FnMut(Vec<HomeContinueReadingDto>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let mut changes = crate::revision::subscribe();
    emit(load_continue_reading(&db, exclude_r18).await?)?;
    while changes.changed().await.is_ok() {
        emit(load_continue_reading(&db, exclude_r18).await?)?;
    }
    Ok(())
}

pub async fn watch_recently_added_on_home(
    exclude_r18: bool,
    mut emit: impl FnMut(Vec<HomeRecentlyAddedDto>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let mut changes = crate::revision::subscribe();
    emit(load_recently_added(&db, exclude_r18).await?)?;
    while changes.changed().await.is_ok() {
        emit(load_recently_added(&db, exclude_r18).await?)?;
    }
    Ok(())
}

pub async fn watch_home_library_alerts(
    mut emit: impl FnMut(Vec<HomeLibraryAlertDto>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let mut changes = crate::revision::subscribe();
    emit(load_home_library_alerts(&db).await?)?;
    while changes.changed().await.is_ok() {
        emit(load_home_library_alerts(&db).await?)?;
    }
    Ok(())
}

async fn load_continue_reading(
    db: &DatabaseConnection,
    exclude_r18: bool,
) -> Result<Vec<HomeContinueReadingDto>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        db.get_database_backend(),
        continue_reading_sql(exclude_r18, reading_history_retention_cutoff_ms(now_ms())),
        r18_values(exclude_r18, 1),
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(HomeContinueReadingDto {
                last_read_time_ms: row.try_get("", "last_read_time").unwrap_or(0),
                comic_id: row.try_get("", "comic_id").unwrap_or_default(),
                title: row.try_get("", "title").unwrap_or_default(),
                page_index: row.try_get("", "page_index").ok(),
            })
        })
        .collect()
}

async fn load_recently_added(
    db: &DatabaseConnection,
    exclude_r18: bool,
) -> Result<Vec<HomeRecentlyAddedDto>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        db.get_database_backend(),
        recently_added_sql(exclude_r18),
        r18_values(exclude_r18, 1),
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(HomeRecentlyAddedDto {
                comic_id: row.try_get("", "comic_id").unwrap_or_default(),
                title: row.try_get("", "title").unwrap_or_default(),
                library_id: row.try_get("", "library_id").unwrap_or_default(),
                library_display_name: row.try_get("", "library_name").unwrap_or_default(),
                created_at_ms: row.try_get("", "created_at").unwrap_or(0),
            })
        })
        .collect()
}

async fn load_library_home_stats(
    db: &DatabaseConnection,
    exclude_r18: bool,
) -> Result<Vec<LibraryHomeStatDto>, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        db.get_database_backend(),
        library_stats_sql(exclude_r18),
        r18_values(exclude_r18, 2),
    );
    let rows = db.query_all(stmt).await.map_err(|e| map_db_err(&e))?;
    rows.into_iter()
        .map(|row| {
            Ok(LibraryHomeStatDto {
                library_id: row.try_get("", "library_id").unwrap_or_default(),
                comic_count: row.try_get::<i32>("", "c_comic").unwrap_or(0),
                series_count: row.try_get::<i32>("", "c_series").unwrap_or(0),
                unclassified_count: row.try_get::<i32>("", "c_unclassified").unwrap_or(0),
                last_successful_sync_at_ms: row
                    .try_get::<Option<i64>>("", "last_sync")
                    .unwrap_or(None),
            })
        })
        .collect()
}

async fn load_counts(
    db: &DatabaseConnection,
    exclude_r18: bool,
) -> Result<HomePageCountsDto, HentaiError> {
    let stmt = Statement::from_sql_and_values(
        db.get_database_backend(),
        counts_sql(exclude_r18),
        r18_values(exclude_r18, 2),
    );
    let row = db.query_one(stmt).await.map_err(|e| map_db_err(&e))?;
    let Some(row) = row else {
        return Ok(HomePageCountsDto::default());
    };
    Ok(HomePageCountsDto {
        comic_count: row.try_get::<i32>("", "c_comic").unwrap_or(0),
        tag_count: row.try_get::<i32>("", "c_tag").unwrap_or(0),
        series_count: row.try_get::<i32>("", "c_series").unwrap_or(0),
        author_count: row.try_get::<i32>("", "c_author").unwrap_or(0),
        library_count: row.try_get::<i32>("", "c_library").unwrap_or(0),
    })
}

async fn load_home_library_alerts(
    db: &DatabaseConnection,
) -> Result<Vec<HomeLibraryAlertDto>, HentaiError> {
    let models = crate::entity::prelude::Libraries::find()
        .all(db)
        .await
        .map_err(|e| map_db_err(&e))?;
    let now = now_ms();
    let mut alerts = Vec::new();
    for model in models {
        if let Some(kind) = classify_sync_alert(&model, now, db).await? {
            alerts.push(HomeLibraryAlertDto {
                library_id: model.library_id.clone(),
                display_name: model.name.clone(),
                kind,
                last_success_at_ms: model.last_successful_sync_at,
                last_error_message: model.last_sync_error.clone(),
                stale_days: stale_days_for(&model, now),
            });
        }
    }
    Ok(alerts)
}

async fn classify_sync_alert(
    model: &crate::entity::libraries::Model,
    now_ms: i64,
    db: &DatabaseConnection,
) -> Result<Option<HomeLibraryAlertKindDto>, HentaiError> {
    if let Some(error) = model.last_sync_error.as_deref().filter(|s| !s.is_empty()) {
        return Ok(Some(if is_remote_unreachable_message(error) {
            HomeLibraryAlertKindDto::RemoteUnreachable
        } else {
            HomeLibraryAlertKindDto::SyncFailed
        }));
    }
    if is_stale_sync(model, now_ms, db).await? {
        return Ok(Some(HomeLibraryAlertKindDto::StaleSync));
    }
    Ok(None)
}

fn is_remote_unreachable_message(message: &str) -> bool {
    let lower = message.to_ascii_lowercase();
    lower.contains("不可达")
        || lower.contains("不可读")
        || lower.contains("凭证")
        || lower.contains("认证")
        || lower.contains("连接")
        || lower.contains("401")
        || lower.contains("403")
        || lower.contains("unreachable")
        || lower.contains("auth")
}

async fn is_stale_sync(
    model: &crate::entity::libraries::Model,
    now_ms: i64,
    db: &DatabaseConnection,
) -> Result<bool, HentaiError> {
    let scan_interval =
        crate::library::parse_scan_interval(&model.scan_interval).unwrap_or(ScanInterval::Disabled);
    let Some(threshold_ms) = scan_interval.staleness_threshold_ms() else {
        return Ok(false);
    };
    if let Some(last_success) = model.last_successful_sync_at {
        return Ok(now_ms.saturating_sub(last_success) > threshold_ms);
    }
    let comic_count = count_comics_for_library(db, &model.library_id).await?;
    Ok(comic_count > 0)
}

fn stale_days_for(model: &crate::entity::libraries::Model, now_ms: i64) -> Option<i32> {
    const DAY_MS: i64 = 24 * 60 * 60 * 1000;
    let last = model.last_successful_sync_at?;
    let days = crate::util::i64_to_i32((now_ms - last).max(0) / DAY_MS);
    Some(days.max(1))
}

async fn count_comics_for_library(
    db: &DatabaseConnection,
    library_id: &str,
) -> Result<i32, HentaiError> {
    let row = db
        .query_one(Statement::from_sql_and_values(
            db.get_database_backend(),
            "SELECT COUNT(*) AS c FROM comics WHERE library_id = ?",
            vec![Value::from(library_id)],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row
        .and_then(|r| r.try_get::<i32>("", "c").ok())
        .unwrap_or(0))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn library_model(
        last_sync_error: Option<&str>,
        last_successful_sync_at: Option<i64>,
        scan_interval: &str,
    ) -> crate::entity::libraries::Model {
        crate::entity::libraries::Model {
            library_id: "lib-1".to_string(),
            name: "Test".to_string(),
            kind: "local".to_string(),
            catalog_kind: "comic".to_string(),
            root_path: "/tmp/lib".to_string(),
            username: String::new(),
            allow_http: 0,
            scan_on_startup: 0,
            scan_interval: scan_interval.to_string(),
            enabled_resource_format_categories: "[]".to_string(),
            created_at: 0,
            pinned: 0,
            sidebar_order: 0,
            last_successful_sync_at,
            last_sync_error: last_sync_error.map(str::to_string),
            image_set_resource_mutation: 0,
            image_set_managed_layout: 0,
        }
    }

    #[test]
    fn remote_unreachable_classified_from_error_message() {
        let model = library_model(Some("远程库不可达: timeout"), None, "disabled");
        assert!(is_remote_unreachable_message(
            model.last_sync_error.as_deref().unwrap()
        ));
    }

    #[test]
    fn sync_failed_when_error_not_unreachable() {
        let model = library_model(Some("解析 CBZ 失败"), None, "disabled");
        let error = model.last_sync_error.as_deref().unwrap();
        assert!(!is_remote_unreachable_message(error));
    }

    #[test]
    fn stale_days_at_least_one() {
        let model = library_model(None, Some(0), "weekly");
        let days = stale_days_for(&model, 3 * 24 * 60 * 60 * 1000).unwrap();
        assert!(days >= 1);
    }
}
