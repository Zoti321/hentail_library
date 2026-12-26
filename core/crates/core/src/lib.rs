#![cfg_attr(
    test,
    allow(
        clippy::unwrap_used,
        clippy::expect_used,
        clippy::panic,
        clippy::needless_raw_string_hashes,
        unused_must_use,
        clippy::cast_possible_wrap,
        clippy::assert_is_empty,
        clippy::stable_sort_primitive,
        clippy::redundant_clone
    )
)]

#[cfg(test)]
extern crate self as hentai_core;

pub mod author;
pub mod catalog;
pub mod character;
mod chip_browse;
pub use chip_browse::{ChipBrowse, ChipFilter, ChipMatch};
pub mod chip_catalog;
pub mod comic;
pub mod comic_collection;
pub mod comic_id;
mod comic_reading_status;
pub mod db;
pub mod db_snapshot;
pub mod entity;
pub mod error;
pub mod formats;
pub mod history;
pub mod home;
pub mod image_cache;
pub mod image_set;
pub mod library;
pub mod library_write;
pub mod metadata_backup;
pub mod metadata_lock;
pub mod metadata_provider;
pub mod migration;
pub mod named_facet;
pub mod parody;
pub mod path_migration;
pub mod probe;
pub mod reader;
pub mod reading_activity;
pub mod resource;
pub mod resource_analysis;
pub mod resource_metadata;
pub mod resource_verification;
pub mod revision;
pub mod runtime;
pub mod search;
pub use search::SearchRelaxSuggestionDto;
pub mod series;
pub mod series_id;
pub mod sync;
pub mod tag;
pub mod thumbnail;
pub mod util;

pub use author::{
    add_author, add_author_link, apply_author_detail_edit, author_merge_unsupported_error,
    clear_author_image, count_all_authors, count_author_attachments, delete_author_link,
    delete_authors_by_names, fetch_author_name_page, fetch_author_names_page_result,
    fetch_authors_page, fetch_authors_page_result, get_author_detail, list_all_author_names,
    list_all_authors, list_author_links, list_author_names_for_form, list_distinct_author_names,
    load_author_image, load_author_image_thumbnail, regenerate_author_image_thumbnails,
    reject_author_merge, rename_author, rename_author_identity, replace_comic_authors,
    replace_image_set_authors, resolve_author_image, set_author_image, update_author_link,
    watch_authors, AuthorDetailDto, AuthorFacetCountDto, AuthorIdentity, AuthorImageRef,
    AuthorImageSlot, AuthorImageSource, AuthorLinkDto, AuthorLinkPlatform, AuthorTopComicDto,
    PagedAuthorIdentitiesDto, PagedAuthorNamesDto,
};
pub use character::{list_all_characters, list_distinct_characters};
pub use comic::{
    apply_comic_metadata_bulk_patch, author_refs_from_names, count_all, count_trashed_comics,
    fetch_comics_browse_page, fetch_comics_page, fetch_trashed_comics_page, find_comic_by_id,
    find_comics_by_ids, is_comic_trashed, list_trashed_comic_ids, now_ms, paginate, purge_comics,
    restore_comics, search_by_keyword, search_by_keyword_page, search_by_tag_expression,
    search_by_tag_expression_page, set_comic_meta_locks, trash_comics, update_comic_user_meta,
    BulkPatchResultDto, ComicAuthorDto, ComicBrowseItemDto, ComicDto, ComicFilterDto,
    ComicGrouping, ComicMetaLocks, ComicMetadataBulkPatch, ComicPurgeResultDto, ComicSortFieldDto,
    ComicSortOptionDto, MultiValueOp, MultiValuePatch, PageRequestDto, PageWindow,
    PagedComicBrowseResultDto, PagedComicResultDto, PagedTrashedComicResultDto, PublishedAtPatch,
    ScalarPatch, SetComicMetaLocksDto, TrashedComicCountsDto, TrashedComicDto,
    UpdateComicUserMetaDto, BULK_PATCH_MAX_IDS,
};
pub use comic_collection::{
    add_comic_collection_members, comic_collection_id, create_comic_collection,
    delete_comic_collection, get_comic_collection, list_comic_collections,
    remove_comic_collection_members, rename_comic_collection, reorder_comic_collection_members,
    ComicCollectionDto,
};
pub use comic_id::{comic_id_from_normalized_path, comic_id_from_path, normalize_path_for_key};
pub use comic_reading_status::{
    get_comic_reading_status, set_comic_reading_status, ComicReadingStatus,
};
pub use db::{connection, db_config, init_db, init_db_at_path, shutdown_db};
pub use error::{HentaiError, HentaiErrorCode};
pub use history::{
    clear_all_reading, delete_reading_by_comic_id, delete_reading_by_comic_ids,
    fetch_reading_history_section_counts, fetch_reading_page, get_reading_by_comic_id,
    list_all_reading, list_read_page_indexes, reading_history_retention_cutoff_ms,
    reading_history_section_bounds, record_reading, watch_reading_history_changes,
    PagedReadingHistoryDto, ReadPageIndexDto, ReadingHistoryDto, ReadingHistorySectionBounds,
    ReadingHistoryTimeSectionCountsDto, READING_HISTORY_RETENTION_DAYS,
};
pub use home::{
    watch_continue_reading_top5, watch_home_library_alerts, watch_home_page_counts,
    watch_library_home_stats, watch_recently_added_on_home, HomeContinueReadingDto,
    HomeLibraryAlertDto, HomeLibraryAlertKindDto, HomePageCountsDto, HomeRecentlyAddedDto,
    LibraryHomeStatDto,
};
pub use image_set::{
    backfill_artworks_for_library, build_artwork_read_pages, build_image_set_read_pages,
    cancel_image_set_ingest, complete_image_set_ingest, copy_images_into_image_set,
    count_trashed_artworks, count_trashed_image_sets, create_artwork,
    delete_image_set_images_on_disk, enqueue_image_set_covers_low,
    enqueue_image_set_image_thumbs_low, ensure_image_set_cover, ensure_image_set_image_thumb,
    fetch_image_sets_page, fetch_trashed_image_sets_page, find_image_set_cover,
    find_image_set_image_thumb, get_artwork_facets, get_image_set_facet_cache,
    get_image_set_facets, get_image_set_library_gates, image_set_image_thumb_needs_generation,
    invalidate_image_set_cover, invalidate_image_set_image_thumb, is_image_set_trashed,
    list_artworks, list_image_set_cover_targets, list_image_set_image_thumb_targets,
    list_image_set_images, list_image_set_ingest_sessions, list_image_sets,
    list_trashed_artwork_entries, list_unclassified_resources, merge_artworks, move_artwork_pages,
    purge_artwork_pages, purge_artworks, purge_image_sets, reopen_image_set_ingest,
    reorder_artwork_pages, reorder_artworks, restore_artwork_pages, restore_artworks,
    restore_image_sets, retire_image_set_ingest_source, run_image_set_ingest,
    set_image_set_meta_locks, set_image_set_resource_mutation, split_artwork,
    start_image_set_ingest, store_image_set_cover, store_image_set_image_thumb,
    summarize_unclassified_resources, trash_artwork_pages, trash_artworks, trash_image_sets,
    update_artwork_facets, update_artwork_links, update_artwork_title, update_image_set_facets,
    update_image_set_user_meta, watch_image_set_cover_events, watch_image_set_image_thumb_events,
    ArtworkDto, ArtworkFacetsDto, ImageSetAuthorGroupDto, ImageSetCatalogItemDto, ImageSetCoverDto,
    ImageSetCoverEvent, ImageSetDto, ImageSetFacetFilterDto, ImageSetFacetsDto, ImageSetFilterDto,
    ImageSetGroupingDto, ImageSetImageDto, ImageSetImageThumbDto, ImageSetImageThumbEvent,
    ImageSetIngestReportDto, ImageSetIngestReportLineDto, ImageSetIngestSessionDto,
    ImageSetLibraryGatesDto, ImageSetPurgeResultDto, ImageSetSortFieldDto, ImageSetSortOptionDto,
    PagedImageSetCatalogDto, PagedTrashedImageSetResultDto, SetImageSetMetaLocksDto,
    TrashedArtworkEntry, TrashedImageSetCountsDto, TrashedImageSetDto, UnclassifiedResourceDto,
    UnclassifiedResourceSummaryDto, UpdateArtworkFacetsDto, UpdateImageSetFacetsDto,
    UpdateImageSetUserMetaDto,
};
pub use library::{
    clear_remote_library_credentials, create_image_set_local_library, create_local_library,
    create_remote_library, delete_library, is_image_set_catalog, library_id_from_root,
    library_id_from_webdav_root, list_libraries, normalize_webdav_root,
    parse_resource_format_categories_json, parse_scan_interval, record_library_sync_failure,
    record_library_sync_success, resolve_access_for_comic, resolve_browse_library_id,
    serialize_resource_format_categories, set_all_libraries_scan_on_startup,
    set_remote_library_credentials, update_library_resource_format_categories,
    update_library_settings, update_library_sidebar_layout, update_local_library_root,
    update_remote_library, LibraryDto, LibrarySidebarPlacement, RemoteLibraryCredential,
    ResolvedAccess, ScanInterval,
};
pub use metadata_backup::{
    export_comic_metadata, import_comic_metadata, peek_metadata_backup_manifest,
    preview_import_comic_metadata, AmbiguousSample, ComicExportRecord, ComicMetaExportRecord,
    ExportComicMetadataOptions, ExportOptionsRecord, ImportComicMetadataResult, ImportPlan,
    MatchTier, MetadataBackupManifest, MetadataBackupPayload, NotFoundSample, OrphanFacetsRecord,
    WouldApplySample, SCHEMA_VERSION,
};
pub use metadata_provider::{
    apply_comic_metadata_provider, metadata_write_capability, parse_metadata_provider_envelope,
    MetadataWriteCapability,
};
pub use named_facet::{
    add_named_facet_name, count_all_named_facet_names, count_named_facet_attachments,
    count_named_facet_attachments_batch, delete_named_facet_by_names,
    fetch_management_facet_names_page, fetch_named_facet_names_page, fetch_named_facet_page,
    list_all_named_facet_names, list_distinct_named_facet_names, list_named_facet_for_form,
    merge_named_facet_name, rename_named_facet_name, replace_comic_named_facet,
    replace_image_set_named_facet, JunctionNamedFacet, ManagementFacetKind, NamedFacetFormEntry,
    PagedStringNamesDto,
};
pub use parody::{list_all_parodies, list_distinct_parodies};
pub use probe::{
    probe_library, rebuild_snapshot_after_sync, rebuild_snapshot_from_scan_items,
    LibraryProbeResultDto,
};
pub use reader::{
    clear_reader_page_cache, clear_reader_sessions, close_reader, load_image_set_page_bytes,
    load_page_bytes, load_page_list, load_reader_page, open_artwork_reader, open_image_set_reader,
    open_reader, open_reader_with, prefetch_reader_pages, session_path_and_type,
    writeback_after_open, writeback_with_access, ImageSetReaderSessionDto, ReaderPageCacheRequest,
    ReaderPageDto, ReaderPageListDto, ReaderPageRead, ReaderSessionRead,
};
pub use reading_activity::{
    load_reading_activity_stats, record_reading_activity, refresh_reading_activity_date,
    watch_reading_activity_stats, ReadingActivityStatsDto, ReadingDurationSegmentDto,
};
pub use resource_analysis::{
    check_library_resources, check_library_resources_with, check_one_comic, query_inventory,
    query_media_observations, query_needs_metadata, query_reconciliation_findings,
    query_storage_accounting, InventoryRowDto, MediaCheckSummaryDto, MediaObservationAccessibility,
    MediaObservationDto, NeedsMetadataRowDto, ReconciliationFindingDto, ReconciliationFindingKind,
    StorageAccountingSummaryDto,
};
pub use series::{
    count_all_series, fetch_series_browse_page, fetch_series_comics_metadata,
    fetch_series_comics_page, fetch_series_page, find_series_by_id, find_series_item_by_comic_id,
    get_series_reading_context_by_comic_id, list_series_ordered_comic_ids,
    load_home_series_comic_order_map, search_series_by_keyword, search_series_by_tag_expression,
    set_series_item_sort_order_locked, set_series_items_order, set_series_items_order_checked,
    set_series_meta_locks, update_series_item_sort_order, update_series_user_meta,
    watch_home_series_comic_order_map, PagedSeriesBrowseResultDto, PagedSeriesComicsResultDto,
    PagedSeriesResultDto, SeriesBrowseItemDto, SeriesComicPageItemDto, SeriesComicsMetadataDto,
    SeriesDto, SeriesFilterDto, SeriesGrouping, SeriesItemDto, SeriesMetaLocks,
    SeriesReadingContextDto, SeriesSortFieldDto, SeriesSortOptionDto, SetSeriesMetaLocksDto,
    UpdateSeriesUserMetaDto,
};
pub use series_id::{
    folder_path_from_comic_path, series_id_from_folder_path, series_name_from_folder_path,
};
pub use sync::{
    cancel_sync, comic_id_for_remote_location, confirm_path_migration, create_sync_handle,
    preview_library_sync_plan, refresh_comic_metadata, refresh_library_metadata,
    refresh_series_metadata, reject_path_migration, scan_remote_lightweight, sync_library,
    try_acquire_library_write_lock, LibrarySyncCandidatePlanDto, LibrarySyncCountsDto,
    RefreshLibraryResultDto, RefreshSeriesProgressDto, RefreshSeriesResultDto, RemoteScanOutcome,
    ResourceFormatCategory, SyncHandle, SyncLibraryPhaseDto, SyncLibraryProgressDto,
    SyncLibraryRouteDto, SyncPlanAmbiguousDto, SyncPlanAmbiguousPairDto, SyncPlanComicRefDto,
    SyncPlanMigrationDto, SyncScanMode,
};
pub use tag::{import_tag_dictionary, TagDictionaryImportResult};
pub use thumbnail::{
    delete_thumbnails_by_comic_ids, enqueue_thumbnails_low, ensure_thumbnail,
    find_series_thumbnail_by_series_id, find_thumbnail_by_comic_id, resolve_series_cover,
    set_comic_thumbnail_from_page, set_series_thumbnail_from_page, watch_thumbnail_events,
    ComicThumbnailDto, SeriesCoverSource, SeriesThumbnailDto, ThumbnailEvent, ThumbnailPriority,
};
pub mod publication_date_recognition;
