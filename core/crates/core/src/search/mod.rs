//! Catalog FTS5 search documents (Comic / Series browse keyword).
//!
//! Match planning, shared browse predicates, snippets, and zero-hit relax
//! suggestions live here. Comic/Series repositories only assemble pages and
//! wrap suggestions as best-effort.

mod browse_predicate;
mod maintain;
mod match_query;
mod snippet;
mod suggest;

pub use browse_predicate::{
    push_browse_query_predicate, BrowseSearchTables, COMIC_BROWSE_SEARCH_TABLES,
    SERIES_BROWSE_SEARCH_TABLES,
};
pub use maintain::{
    delete_comic_search_docs, delete_series_search_docs, refresh_comic_search_doc_by_id,
    refresh_search_docs_for_comic_ids, refresh_series_search_docs_for_comic,
    reindex_all_search_docs, upsert_comic_search_doc, upsert_comic_search_docs_from_dtos,
    upsert_series_search_doc, upsert_series_search_docs_for_library,
};
pub use match_query::{
    build_fts_match_query, escape_fts_token, plan_browse_match, BrowseMatchPlan, TRIGRAM_MIN_CHARS,
};
pub use snippet::{comic_snippets_for_ids, series_snippets_for_ids};
pub use suggest::{
    suggest_comic_browse_relaxations, suggest_series_browse_relaxations, SearchRelaxSuggestionDto,
};
