//! Shared browse-keyword WHERE fragments for Comic / Series search documents.
//!
//! Callers own facet AND / visibility; this module only pushes the keyword
//! predicate (FTS and/or short-token `instr`), fail-closed on empty plans.

use sea_orm::Value;

use crate::search::plan_browse_match;

/// Table names and SQL shapes that differ between Comic and Series search docs.
#[derive(Debug, Clone, Copy)]
pub struct BrowseSearchTables {
    /// Outer alias column qualified id, e.g. `c.comic_id` / `s.series_id`.
    pub outer_id: &'static str,
    pub doc_table: &'static str,
    pub fts_table: &'static str,
    pub doc_id_col: &'static str,
    /// `lower(…)` body inside `instr` (columns joined with spaces).
    pub instr_concat: &'static str,
}

pub const COMIC_BROWSE_SEARCH_TABLES: BrowseSearchTables = BrowseSearchTables {
    outer_id: "c.comic_id",
    doc_table: "comic_search_doc",
    fts_table: "comic_search_fts",
    doc_id_col: "comic_id",
    instr_concat: "d.title || ' ' || d.authors || ' ' || d.tags || ' ' || \
               d.characters || ' ' || d.parodies || ' ' || d.description",
};

pub const SERIES_BROWSE_SEARCH_TABLES: BrowseSearchTables = BrowseSearchTables {
    outer_id: "s.series_id",
    doc_table: "series_search_doc",
    fts_table: "series_search_fts",
    doc_id_col: "series_id",
    instr_concat: "d.name || ' ' || d.authors || ' ' || d.tags || ' ' || \
               d.characters || ' ' || d.parodies || ' ' || d.folder_leaf",
};

/// Empty tokenization → `1=0` (never omit the predicate / full catalog).
///
/// When `library_id` is set, each search-doc subquery also filters
/// `d.library_id` so short-token `instr` / FTS candidate scans stay library-scoped.
pub fn push_browse_query_predicate(
    parts: &mut Vec<String>,
    values: &mut Vec<Value>,
    query: &str,
    tables: BrowseSearchTables,
    library_id: Option<&str>,
) {
    let Some(plan) = plan_browse_match(query) else {
        parts.push("1=0".to_string());
        return;
    };
    let lib_sql = if library_id.is_some() {
        " AND d.library_id = ?"
    } else {
        ""
    };
    let mut or_parts: Vec<String> = Vec::new();
    if let Some(match_q) = plan.fts_match {
        or_parts.push(format!(
            "{outer} IN (\
             SELECT d.{id} FROM {doc} d \
             WHERE d.rowid IN (\
               SELECT rowid FROM {fts} WHERE {fts} MATCH ?\
             ){lib})",
            outer = tables.outer_id,
            id = tables.doc_id_col,
            doc = tables.doc_table,
            fts = tables.fts_table,
            lib = lib_sql,
        ));
        push_sqlite_text(values, match_q);
        if let Some(lib) = library_id {
            push_sqlite_text(values, lib.to_string());
        }
    }
    for needle in plan.substrings {
        or_parts.push(format!(
            "{outer} IN (\
             SELECT d.{id} FROM {doc} d \
             WHERE instr(lower({concat}), ?) > 0{lib})",
            outer = tables.outer_id,
            id = tables.doc_id_col,
            doc = tables.doc_table,
            concat = tables.instr_concat,
            lib = lib_sql,
        ));
        push_sqlite_text(values, needle);
        if let Some(lib) = library_id {
            push_sqlite_text(values, lib.to_string());
        }
    }
    if or_parts.is_empty() {
        parts.push("1=0".to_string());
        return;
    }
    if or_parts.len() == 1 {
        parts.push(or_parts.pop().expect("one"));
    } else {
        parts.push(format!("({})", or_parts.join(" OR ")));
    }
}

fn push_sqlite_text(values: &mut Vec<Value>, text: String) {
    values.push(Value::String(Some(Box::new(text))));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn library_id_scopes_fts_and_instr_subqueries() {
        let mut parts = Vec::new();
        let mut values = Vec::new();
        push_browse_query_predicate(
            &mut parts,
            &mut values,
            "naruto",
            COMIC_BROWSE_SEARCH_TABLES,
            Some("lib-a"),
        );
        assert_eq!(parts.len(), 1);
        assert!(parts[0].contains("d.library_id = ?"), "sql={}", parts[0]);
        assert_eq!(values.len(), 2);
    }

    #[test]
    fn short_token_instr_also_binds_library_id() {
        let mut parts = Vec::new();
        let mut values = Vec::new();
        push_browse_query_predicate(
            &mut parts,
            &mut values,
            "群交",
            COMIC_BROWSE_SEARCH_TABLES,
            Some("lib-b"),
        );
        assert!(parts[0].contains("instr(lower("));
        assert!(parts[0].contains("d.library_id = ?"));
        assert_eq!(values.len(), 2);
    }
}
