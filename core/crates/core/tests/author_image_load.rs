#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Author image user upload: set / resolve / load / clear + migration wipe of platform cache.

mod common;

use std::io::Cursor;
use std::path::Path;

use hentai_core::{
    add_author, clear_author_image, connection, init_db_at_path, load_author_image,
    load_author_image_thumbnail, resolve_author_image, set_author_image, AuthorImageSlot,
    AuthorImageSource,
};
use image::{ImageBuffer, ImageFormat, Rgb};
use sea_orm::{ConnectionTrait, Statement};
use tempfile::TempDir;

fn png_bytes(width: u32, height: u32, color: [u8; 3]) -> Vec<u8> {
    let img: ImageBuffer<Rgb<u8>, Vec<u8>> = ImageBuffer::from_pixel(width, height, Rgb(color));
    let mut out = Vec::new();
    img.write_to(&mut Cursor::new(&mut out), ImageFormat::Png)
        .expect("encode png");
    out
}

#[test]
fn set_resolve_load_clear_author_image_slots_independently() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        let author_id = runtime.block_on(async {
            init_db_at_path(temp.path().join("author_image.sqlite"))
                .await
                .expect("init db");
            add_author("Painter").await.expect("author").id
        });

        let avatar_src = png_bytes(120, 80, [255, 0, 0]);
        let banner_src = png_bytes(90, 90, [0, 0, 255]);

        runtime
            .block_on(set_author_image(
                author_id,
                AuthorImageSlot::Avatar,
                avatar_src,
            ))
            .expect("set avatar");
        runtime
            .block_on(set_author_image(
                author_id,
                AuthorImageSlot::Background,
                banner_src,
            ))
            .expect("set banner");

        let resolved = runtime
            .block_on(resolve_author_image(author_id))
            .expect("resolve");
        assert_eq!(resolved.avatar_source, AuthorImageSource::UserUploaded);
        assert_eq!(resolved.background_source, AuthorImageSource::UserUploaded);

        let avatar_hd = load_author_image(author_id, AuthorImageSlot::Avatar)
            .expect("load avatar")
            .expect("avatar bytes");
        let banner_hd = load_author_image(author_id, AuthorImageSlot::Background)
            .expect("load banner")
            .expect("banner bytes");
        assert_ne!(avatar_hd, [] as [u8; 0]);
        assert_ne!(banner_hd, [] as [u8; 0]);
        assert_ne!(avatar_hd, banner_hd);

        let avatar_thumb = runtime
            .block_on(load_author_image_thumbnail(
                author_id,
                AuthorImageSlot::Avatar,
            ))
            .expect("thumb avatar")
            .expect("avatar thumb bytes");
        let banner_thumb = runtime
            .block_on(load_author_image_thumbnail(
                author_id,
                AuthorImageSlot::Background,
            ))
            .expect("thumb banner")
            .expect("banner thumb bytes");
        assert_ne!(avatar_thumb, [] as [u8; 0]);
        assert_ne!(banner_thumb, [] as [u8; 0]);
        assert_ne!(avatar_thumb, banner_thumb);
        assert_ne!(avatar_thumb, avatar_hd);

        runtime
            .block_on(clear_author_image(author_id, AuthorImageSlot::Avatar))
            .expect("clear avatar");
        let after_clear = runtime
            .block_on(resolve_author_image(author_id))
            .expect("resolve after clear");
        assert_eq!(after_clear.avatar_source, AuthorImageSource::None);
        assert_eq!(
            after_clear.background_source,
            AuthorImageSource::UserUploaded
        );
        assert_eq!(
            load_author_image(author_id, AuthorImageSlot::Avatar).expect("load cleared"),
            None
        );
        assert!(load_author_image(author_id, AuthorImageSlot::Background)
            .expect("banner still")
            .is_some());
    });
}

#[test]
fn unset_author_has_no_image_and_rejects_bad_bytes() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        let author_id = runtime.block_on(async {
            init_db_at_path(temp.path().join("empty.sqlite"))
                .await
                .expect("init db");
            add_author("Lonely").await.expect("author").id
        });

        let image = runtime
            .block_on(resolve_author_image(author_id))
            .expect("resolve");
        assert_eq!(image.avatar_source, AuthorImageSource::None);
        assert_eq!(image.background_source, AuthorImageSource::None);
        assert_eq!(
            load_author_image(author_id, AuthorImageSlot::Avatar).expect("load"),
            None
        );

        let err = runtime.block_on(set_author_image(
            author_id,
            AuthorImageSlot::Avatar,
            b"not-an-image".to_vec(),
        ));
        assert!(err.is_err());
    });
}

#[test]
fn migration_wipes_platform_cache_table_and_display_name() {
    common::with_global_db(|| {
        let temp = TempDir::new().expect("tempdir");
        let db_path = seed_db_ready_for_000040(temp.path());
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        runtime.block_on(async {
            init_db_at_path(&db_path).await.expect("migrate 000040");
            let db = connection().expect("connection");
            let cache_gone = db
                .query_one(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    "SELECT 1 FROM sqlite_master WHERE type='table' AND name='author_image_cache'"
                        .to_string(),
                ))
                .await
                .expect("q");
            assert!(cache_gone.is_none(), "author_image_cache must be dropped");
            let thumbs = db
                .query_one(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    "SELECT 1 FROM sqlite_master WHERE type='table' AND name='author_image_thumbnails'"
                        .to_string(),
                ))
                .await
                .expect("q")
                .is_some();
            assert!(thumbs);
            let cols = db
                .query_all(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    "PRAGMA table_info(author_links)".to_string(),
                ))
                .await
                .expect("pragma");
            let names: Vec<String> = cols
                .into_iter()
                .map(|row| row.try_get_by_index::<String>(1).expect("name"))
                .collect();
            assert!(!names.iter().any(|n| n == "platform_display_name"));
            let link = db
                .query_one(Statement::from_string(
                    sea_orm::DatabaseBackend::Sqlite,
                    "SELECT url FROM author_links WHERE id = 1".to_string(),
                ))
                .await
                .expect("link")
                .expect("row");
            assert_eq!(
                link.try_get_by_index::<String>(0).expect("url"),
                "https://www.pixiv.net/users/1"
            );
        });
    });
}

/// Post-000039 shape with cache rows + display name; only 000040 left to apply.
fn seed_db_ready_for_000040(dir: &Path) -> std::path::PathBuf {
    let db_path = dir.join("pre40.sqlite");
    let conn = rusqlite::Connection::open(&db_path).expect("open");
    conn.execute_batch(
        "
        CREATE TABLE IF NOT EXISTS seaql_migrations (
          version TEXT PRIMARY KEY NOT NULL,
          applied_at INTEGER NOT NULL
        );
        CREATE TABLE authors (
          id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
          name TEXT NOT NULL UNIQUE
        );
        INSERT INTO authors (id, name) VALUES (1, 'Old');
        CREATE TABLE author_links (
          id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
          author_id INTEGER NOT NULL,
          platform TEXT NOT NULL,
          url TEXT NOT NULL,
          platform_display_name TEXT,
          sort_key INTEGER NOT NULL DEFAULT 0,
          version INTEGER NOT NULL DEFAULT 1,
          FOREIGN KEY(author_id) REFERENCES authors(id) ON DELETE CASCADE
        );
        INSERT INTO author_links
          (id, author_id, platform, url, platform_display_name, sort_key, version)
        VALUES (1, 1, 'pixiv', 'https://www.pixiv.net/users/1', 'Alias', 0, 1);
        CREATE TABLE author_image_cache (
          author_link_id INTEGER NOT NULL,
          slot TEXT NOT NULL,
          profile_url TEXT NOT NULL,
          image_url TEXT,
          checked_at INTEGER NOT NULL,
          fetched_at INTEGER,
          cache_key TEXT,
          link_version INTEGER NOT NULL,
          PRIMARY KEY (author_link_id, slot)
        );
        INSERT INTO author_image_cache
          (author_link_id, slot, profile_url, image_url, checked_at, fetched_at, cache_key, link_version)
        VALUES (1, 'avatar', 'https://www.pixiv.net/users/1', 'https://img/a.png', 1, 1, 'k', 1);
        ",
    )
    .expect("seed schema");
    let prior = [
        "m20240630_000002_drift_v2_seed",
        "m20240630_000003_thumbnail_columns",
        "m20240703_000004_drop_series_reading_histories",
        "m20250705_000005_comic_meta_split",
        "m20250705_000006_folder_series",
        "m20250705_000007_restore_series_reading_histories",
        "m20260717_000008_ensure_greenfield_schema",
        "m20260718_000009_user_set_and_series_thumbnails",
        "m20260801_000010_drop_series_reading_histories",
        "m20260801_000011_series_item_sort_order_real",
        "m20260801_000012_metadata_field_locks",
        "m20260805_000013_title_name_sort_keys",
        "m20260812_000014_multi_local_libraries",
        "m20260812_000015_remote_library_fields",
        "m20260815_000016_library_scan_settings",
        "m20260817_000017_library_sidebar_pin_order",
        "m20260903_000018_comic_languages",
        "m20260903_000019_comic_parodies",
        "m20260903_000020_comic_characters",
        "m20260927_000021_home_sync_and_resource_snapshots",
        "m20261002_000022_comic_trash",
        "m20261003_000023_author_stable_identity",
        "m20261004_000024_comic_thumbnail_source_page",
        "m20261006_000025_author_platform_images",
        "m20261109_000026_reading_activity_stats",
        "m20261109_000027_backfill_finished_from_history",
        "m20261114_000028_comic_content_fingerprints",
        "m20261114_000029_single_comic_language",
        "m20261114_000030_resource_metadata",
        "m20261116_000031_library_catalog_kind",
        "m20261116_000032_image_set_catalog",
        "m20261118_000033_image_set_name_lock",
        "m20261118_000034_image_set_facets",
        "m20261118_000035_image_set_created_at",
        "m20261120_000036_image_set_workspace",
        "m20261120_000037_image_set_image_dimensions",
        "m20261120_000038_image_set_thumbnails",
        "m20261122_000039_catalog_search_fts",
    ];
    for version in prior {
        conn.execute(
            "INSERT INTO seaql_migrations (version, applied_at) VALUES (?1, 1)",
            [version],
        )
        .expect("mark migration");
    }
    db_path
}
