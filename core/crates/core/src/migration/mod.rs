use sea_orm_migration::prelude::*;

mod m20240630_000002_drift_v2_seed;
mod m20240630_000003_thumbnail_columns;
mod m20240703_000004_drop_series_reading_histories;
mod m20250705_000005_comic_meta_split;
mod m20250705_000006_folder_series;
mod m20250705_000007_restore_series_reading_histories;
mod m20260717_000008_ensure_greenfield_schema;
mod m20260718_000009_user_set_and_series_thumbnails;
mod m20260801_000010_drop_series_reading_histories;
mod m20260801_000011_series_item_sort_order_real;
mod m20260801_000012_metadata_field_locks;
mod m20260805_000013_title_name_sort_keys;
mod m20260812_000014_multi_local_libraries;
mod m20260812_000015_remote_library_fields;
mod m20260815_000016_library_scan_settings;
mod m20260817_000017_library_sidebar_pin_order;
mod m20260903_000018_comic_languages;
mod m20260903_000019_comic_parodies;
mod m20260903_000020_comic_characters;
mod m20260927_000021_home_sync_and_resource_snapshots;
mod m20261002_000022_comic_trash;
mod m20261003_000023_author_stable_identity;
mod m20261004_000024_comic_thumbnail_source_page;
mod m20261006_000025_author_platform_images;
mod m20261109_000026_reading_activity_stats;
mod m20261109_000027_backfill_finished_from_history;

mod m20261114_000028_comic_content_fingerprints;
mod m20261114_000029_single_comic_language;
mod m20261114_000030_resource_metadata;
mod m20261116_000031_library_catalog_kind;
mod m20261116_000032_image_set_catalog;
mod m20261118_000033_image_set_name_lock;
mod m20261118_000034_image_set_facets;
mod m20261118_000035_image_set_created_at;
mod m20261120_000036_image_set_workspace;
mod m20261120_000037_image_set_image_dimensions;
mod m20261120_000038_image_set_thumbnails;
mod m20261122_000039_catalog_search_fts;
mod m20261123_000040_author_user_image;
mod m20261124_000041_media_observations;
mod m20261128_000042_unclassified_resources;
mod m20261128_000043_image_set_trash;
mod m20261128_000044_path_migration_candidates;
mod m20261128_000045_image_set_content_fingerprints;
mod m20261128_000046_comic_user_collections;
mod m20261129_000047_artworks;
mod m20261130_000048_image_set_ingest;
mod m20261130_000049_drop_image_set_submissions;
mod m20261201_000050_image_set_image_thumbnails;

mod m20261215_000051_library_catalog_revisions;
mod m20261215_000052_publication_date_reports;
mod m20261224_000053_comic_reading_status;
mod m20261224_000054_reading_duration_only;
mod m20261226_000055_catalog_profiles;
mod m20261226_000056_chip_catalogs;
mod m20261226_000057_chip_sources;
pub struct Migrator;

#[async_trait::async_trait]
impl MigratorTrait for Migrator {
    fn migrations() -> Vec<Box<dyn MigrationTrait>> {
        vec![
            Box::new(m20240630_000002_drift_v2_seed::Migration),
            Box::new(m20240630_000003_thumbnail_columns::Migration),
            Box::new(m20240703_000004_drop_series_reading_histories::Migration),
            Box::new(m20250705_000005_comic_meta_split::Migration),
            Box::new(m20250705_000006_folder_series::Migration),
            Box::new(m20250705_000007_restore_series_reading_histories::Migration),
            Box::new(m20260717_000008_ensure_greenfield_schema::Migration),
            Box::new(m20260718_000009_user_set_and_series_thumbnails::Migration),
            Box::new(m20260801_000010_drop_series_reading_histories::Migration),
            Box::new(m20260801_000011_series_item_sort_order_real::Migration),
            Box::new(m20260801_000012_metadata_field_locks::Migration),
            Box::new(m20260805_000013_title_name_sort_keys::Migration),
            Box::new(m20260812_000014_multi_local_libraries::Migration),
            Box::new(m20260812_000015_remote_library_fields::Migration),
            Box::new(m20260815_000016_library_scan_settings::Migration),
            Box::new(m20260817_000017_library_sidebar_pin_order::Migration),
            Box::new(m20260903_000018_comic_languages::Migration),
            Box::new(m20260903_000019_comic_parodies::Migration),
            Box::new(m20260903_000020_comic_characters::Migration),
            Box::new(m20260927_000021_home_sync_and_resource_snapshots::Migration),
            Box::new(m20261002_000022_comic_trash::Migration),
            Box::new(m20261003_000023_author_stable_identity::Migration),
            Box::new(m20261004_000024_comic_thumbnail_source_page::Migration),
            Box::new(m20261006_000025_author_platform_images::Migration),
            Box::new(m20261109_000026_reading_activity_stats::Migration),
            Box::new(m20261109_000027_backfill_finished_from_history::Migration),
            Box::new(m20261114_000028_comic_content_fingerprints::Migration),
            Box::new(m20261114_000029_single_comic_language::Migration),
            Box::new(m20261114_000030_resource_metadata::Migration),
            Box::new(m20261116_000031_library_catalog_kind::Migration),
            Box::new(m20261116_000032_image_set_catalog::Migration),
            Box::new(m20261118_000033_image_set_name_lock::Migration),
            Box::new(m20261118_000034_image_set_facets::Migration),
            Box::new(m20261118_000035_image_set_created_at::Migration),
            Box::new(m20261120_000036_image_set_workspace::Migration),
            Box::new(m20261120_000037_image_set_image_dimensions::Migration),
            Box::new(m20261120_000038_image_set_thumbnails::Migration),
            Box::new(m20261122_000039_catalog_search_fts::Migration),
            Box::new(m20261123_000040_author_user_image::Migration),
            Box::new(m20261124_000041_media_observations::Migration),
            Box::new(m20261128_000042_unclassified_resources::Migration),
            Box::new(m20261128_000043_image_set_trash::Migration),
            Box::new(m20261128_000044_path_migration_candidates::Migration),
            Box::new(m20261128_000045_image_set_content_fingerprints::Migration),
            Box::new(m20261128_000046_comic_user_collections::Migration),
            Box::new(m20261129_000047_artworks::Migration),
            Box::new(m20261130_000048_image_set_ingest::Migration),
            Box::new(m20261130_000049_drop_image_set_submissions::Migration),
            Box::new(m20261201_000050_image_set_image_thumbnails::Migration),
            Box::new(m20261215_000051_library_catalog_revisions::Migration),
            Box::new(m20261215_000052_publication_date_reports::Migration),
            Box::new(m20261224_000053_comic_reading_status::Migration),
            Box::new(m20261224_000054_reading_duration_only::Migration),
            Box::new(m20261226_000055_catalog_profiles::Migration),
            Box::new(m20261226_000056_chip_catalogs::Migration),
            Box::new(m20261226_000057_chip_sources::Migration),
        ]
    }
}
