//! Image set catalog for Image set libraries: discovery, persistence and manual sync (#584).
//!
//! Sync is reached from [`crate::sync::sync_library`] via `is_image_set_catalog`; it never
//! writes Comic or Series records.

mod artwork;
mod artwork_facets;
mod artwork_read;
mod artwork_trash;
mod catalog;
mod cover;
mod dimensions;
mod discovery;
mod fingerprint;
mod dto;
mod gates;
mod ingest;
pub mod ids;
mod meta;
mod mutation;
mod orchestrator;
mod plan;
mod query;
mod submissions;
mod trash;
pub(crate) mod visibility;
mod workspace;
mod writer;

pub use artwork::{
    backfill_artworks_for_library, create_artwork, list_artworks, merge_artworks, move_artwork_pages,
    reorder_artwork_pages, reorder_artworks, split_artwork, update_artwork_links,
    update_artwork_title, ArtworkDto,
};
pub(crate) use artwork::auto_catalog_unowned_images;
pub use artwork_facets::{
    get_artwork_facets, get_image_set_facet_cache, update_artwork_facets, ArtworkFacetsDto,
    UpdateArtworkFacetsDto,
};
pub use artwork_read::{build_artwork_read_pages, build_image_set_read_pages};
pub use artwork_trash::{
    purge_artwork_pages, purge_artworks, restore_artwork_pages, restore_artworks,
    trash_artwork_pages, trash_artworks,
};
pub use catalog::{
    list_image_set_images, list_image_set_workspace_images, list_image_sets,
    list_unclassified_resources, summarize_unclassified_resources,
};
pub use cover::{
    enqueue_image_set_covers_low, ensure_image_set_cover, find_image_set_cover,
    invalidate_image_set_cover, list_image_set_cover_targets, store_image_set_cover,
    watch_image_set_cover_events, ImageSetCoverDto, ImageSetCoverEvent,
};
pub use dto::{
    ImageSetAuthorGroupDto, ImageSetCatalogItemDto, ImageSetDto, ImageSetFacetFilterDto,
    ImageSetFilterDto, ImageSetGroupingDto, ImageSetImageDto, ImageSetSortFieldDto,
    ImageSetSortOptionDto, PagedImageSetCatalogDto, UnclassifiedResourceDto,
    UnclassifiedResourceSummaryDto,
};
pub use ingest::{
    complete_image_set_ingest, reopen_image_set_ingest, retire_image_set_ingest_source,
    run_image_set_ingest, start_image_set_ingest, ImageSetIngestReportDto,
    ImageSetIngestReportLineDto, ImageSetIngestSessionDto,
};
pub use gates::{
    get_image_set_library_gates, set_image_set_resource_mutation, ImageSetLibraryGatesDto,
};
pub use meta::{
    get_image_set_facets, set_image_set_meta_locks, update_image_set_facets,
    update_image_set_user_meta, ImageSetFacetsDto, SetImageSetMetaLocksDto,
    UpdateImageSetFacetsDto, UpdateImageSetUserMetaDto,
};
pub use mutation::{copy_images_into_image_set, delete_image_set_images_on_disk};
pub(crate) use orchestrator::sync_image_set_library;
pub use query::fetch_image_sets_page;
pub use submissions::{
    add_image_set_submission_members, create_image_set_submission, delete_image_set_submission,
    list_image_set_submissions, remove_image_set_submission_members, rename_image_set_submission,
    reorder_image_set_submission_members, ImageSetSubmissionDto,
};
pub use trash::{
    count_trashed_image_sets, fetch_trashed_image_sets_page, is_image_set_trashed,
    purge_image_sets, restore_image_sets, trash_image_sets, ImageSetPurgeResultDto,
    PagedTrashedImageSetResultDto, TrashedImageSetCountsDto, TrashedImageSetDto,
};
pub use workspace::{reorder_image_set_images, set_image_set_images_excluded};
