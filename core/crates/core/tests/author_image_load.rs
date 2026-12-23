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
use sea_orm_migration::MigratorTrait;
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
    let runtime = tokio::runtime::Runtime::new().expect("runtime");
    runtime.block_on(async {
        let url = format!(
            "sqlite://{}?mode=rwc",
            db_path.to_string_lossy().replace('\\', "/")
        );
        let db = sea_orm::Database::connect(url).await.expect("connect");
        let migrations = hentai_core::migration::Migrator::migrations();
        let count = migrations
            .iter()
            .position(|migration| migration.name() == "m20261122_000039_catalog_search_fts")
            .expect("pre-40 migration")
            + 1;
        hentai_core::migration::Migrator::up(
            &db,
            Some(u32::try_from(count).expect("migration count")),
        )
        .await
        .expect("pre-40 schema");
        db.close().await.expect("close");
    });
    let conn = rusqlite::Connection::open(&db_path).expect("open");
    conn.execute_batch(
        "INSERT INTO authors (id, name) VALUES (1, 'Old');
        INSERT INTO author_links (id,author_id,platform,url,platform_display_name,sort_key,version)
        VALUES(1,1,'pixiv','https://www.pixiv.net/users/1','Alias',0,1);
        INSERT INTO author_image_cache
        (author_link_id,slot,profile_url,image_url,checked_at,fetched_at,cache_key,link_version)
        VALUES(1,'avatar','https://www.pixiv.net/users/1','https://img/a.png',1,1,'k',1);",
    )
    .expect("seed old author");
    db_path
}
