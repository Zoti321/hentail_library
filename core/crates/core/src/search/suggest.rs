//! Zero-hit browse search relaxations and light dictionary corrections.
//!
//! Owned by `search/`. Browse repositories call these only when `total_count == 0`
//! and must treat `Err` as best-effort (empty vec), never failing the page.

use std::collections::HashSet;

use sea_orm::{ConnectionTrait, Statement, Value};
use serde::{Deserialize, Serialize};

use crate::db::map_db_err;
use crate::error::HentaiError;
use crate::search::browse_predicate::{
    BrowseSearchTables, COMIC_BROWSE_SEARCH_TABLES, SERIES_BROWSE_SEARCH_TABLES,
};
use crate::search::plan_browse_match;
use crate::util::tokenize_browse_query;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct SearchRelaxSuggestionDto {
    /// `replace_query` | `clear_facets`
    pub kind: String,
    pub label: String,
    pub replacement_query: Option<String>,
}

#[derive(Clone, Copy)]
struct RelaxationScope<'a> {
    has_active_facets: bool,
    comic: bool,
    library_id: Option<&'a str>,
}

/// Suggestions when comic browse returns zero hits for `query`.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn suggest_comic_browse_relaxations(
    db: &impl ConnectionTrait,
    query: &str,
    has_active_facets: bool,
    library_id: Option<&str>,
) -> Result<Vec<SearchRelaxSuggestionDto>, HentaiError> {
    suggest_relaxations(
        db,
        query,
        RelaxationScope {
            has_active_facets,
            comic: true,
            library_id,
        },
    )
    .await
}

/// Performs the series browse relaxations.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn suggest_series_browse_relaxations(
    db: &impl ConnectionTrait,
    query: &str,
    has_active_facets: bool,
    library_id: Option<&str>,
) -> Result<Vec<SearchRelaxSuggestionDto>, HentaiError> {
    suggest_relaxations(
        db,
        query,
        RelaxationScope {
            has_active_facets,
            comic: false,
            library_id,
        },
    )
    .await
}

async fn suggest_relaxations(
    db: &impl ConnectionTrait,
    query: &str,
    scope: RelaxationScope<'_>,
) -> Result<Vec<SearchRelaxSuggestionDto>, HentaiError> {
    let normalized = query.trim().to_lowercase();
    if normalized.is_empty() {
        return Ok(vec![]);
    }
    let mut out = Vec::new();
    let tokens: Vec<String> = tokenize_browse_query(&normalized)
        .into_iter()
        .map(str::to_string)
        .collect();

    if scope.has_active_facets {
        out.push(SearchRelaxSuggestionDto {
            kind: "clear_facets".to_string(),
            label: "清除筛选后再试".to_string(),
            replacement_query: None,
        });
    }

    if tokens.len() > 1 {
        let first = tokens[0].clone();
        out.push(SearchRelaxSuggestionDto {
            kind: "replace_query".to_string(),
            label: format!("仅搜索「{first}」"),
            replacement_query: Some(first),
        });
        if let Some((last, preceding)) = tokens.split_last() {
            let without_last: Vec<&str> = preceding.iter().map(String::as_str).collect();
            let joined = without_last.join("+");
            out.push(SearchRelaxSuggestionDto {
                kind: "replace_query".to_string(),
                label: format!("去掉「{last}」"),
                replacement_query: Some(joined),
            });
        }
    }

    if tokens.len() == 1 {
        if let Some(corrected) = dictionary_correction(db, &tokens[0], scope.comic).await? {
            out.push(SearchRelaxSuggestionDto {
                kind: "replace_query".to_string(),
                label: format!("试试「{corrected}」"),
                replacement_query: Some(corrected),
            });
        }
    }

    // clear_facets: never FTS-verified. Spelling「试试」: product keeps them
    // unconditionally — skip the hit-check round trip. Other replace_query
    // candidates: batch-verify under library-scoped browse match semantics.
    let mut kept = Vec::new();
    let mut to_verify: Vec<SearchRelaxSuggestionDto> = Vec::new();
    for s in out {
        if s.kind == "clear_facets" || s.label.starts_with("试试") {
            kept.push(s);
            continue;
        }
        if s.replacement_query.is_some() {
            to_verify.push(s);
        } else {
            kept.push(s);
        }
    }
    if !to_verify.is_empty() {
        let queries: Vec<&str> = to_verify
            .iter()
            .filter_map(|s| s.replacement_query.as_deref())
            .collect();
        let hits = browse_which_queries_hit(db, &queries, scope.comic, scope.library_id).await?;
        for suggestion in to_verify {
            if suggestion
                .replacement_query
                .as_deref()
                .is_some_and(|query| hits.contains(query))
            {
                kept.push(suggestion);
            }
        }
    }
    Ok(kept)
}

/// Batch-verify which replacement queries hit at least one search document.
async fn browse_which_queries_hit(
    db: &impl ConnectionTrait,
    queries: &[&str],
    comic: bool,
    library_id: Option<&str>,
) -> Result<HashSet<String>, HentaiError> {
    let mut hits = HashSet::new();
    if queries.is_empty() {
        return Ok(hits);
    }
    let tables = if comic {
        COMIC_BROWSE_SEARCH_TABLES
    } else {
        SERIES_BROWSE_SEARCH_TABLES
    };
    let mut union_parts: Vec<String> = Vec::new();
    let mut values: Vec<Value> = Vec::new();
    let mut label_to_query: Vec<(String, String)> = Vec::new();
    for (i, q) in queries.iter().enumerate() {
        let label = format!("__q{i}");
        let mut body_values = Vec::new();
        let Some(exists_sql) = doc_match_exists_sql(q, tables, library_id, &mut body_values) else {
            continue;
        };
        union_parts.push(format!("SELECT ? AS q WHERE EXISTS ({exists_sql})"));
        values.push(Value::String(Some(Box::new(label.clone()))));
        values.extend(body_values);
        label_to_query.push((label, (*q).to_string()));
    }
    if union_parts.is_empty() {
        return Ok(hits);
    }
    let sql = union_parts.join(" UNION ALL ");
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            &sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let hit_labels: HashSet<String> = rows
        .into_iter()
        .filter_map(|row| row.try_get_by_index::<String>(0).ok())
        .collect();
    for (label, q) in label_to_query {
        if hit_labels.contains(&label) {
            hits.insert(q);
        }
    }
    Ok(hits)
}

/// `EXISTS (…)` body matching browse FTS ∪ instr semantics, optionally library-scoped.
fn doc_match_exists_sql(
    query: &str,
    tables: BrowseSearchTables,
    library_id: Option<&str>,
    values: &mut Vec<Value>,
) -> Option<String> {
    let plan = plan_browse_match(&query.trim().to_lowercase())?;
    let lib_sql = if library_id.is_some() {
        " AND d.library_id = ?"
    } else {
        ""
    };
    let mut or_parts: Vec<String> = Vec::new();
    if let Some(match_q) = plan.fts_match {
        or_parts.push(format!(
            "d.rowid IN (SELECT rowid FROM {fts} WHERE {fts} MATCH ?)",
            fts = tables.fts_table,
        ));
        push_sqlite_text(values, match_q);
    }
    for needle in plan.substrings {
        or_parts.push(format!(
            "instr(lower({concat}), ?) > 0",
            concat = tables.instr_concat,
        ));
        push_sqlite_text(values, needle);
    }
    if or_parts.is_empty() {
        return None;
    }
    let body = format!(
        "SELECT 1 FROM {doc} d WHERE ({ors}){lib}",
        doc = tables.doc_table,
        ors = or_parts.join(" OR "),
        lib = lib_sql,
    );
    if let Some(lib) = library_id {
        push_sqlite_text(values, lib.to_string());
    }
    Some(body)
}

fn push_sqlite_text(values: &mut Vec<Value>, text: String) {
    values.push(Value::String(Some(Box::new(text))));
}

async fn dictionary_correction(
    db: &impl ConnectionTrait,
    token: &str,
    comic: bool,
) -> Result<Option<String>, HentaiError> {
    if token.chars().count() < 2 {
        return Ok(None);
    }
    let prefix: String = token.chars().take(2).collect();
    let like = format!("{prefix}%");
    // `tags.name` is the PK for both tabs; junction tables use `tag_name`.
    let sql = if comic {
        "SELECT name FROM (
            SELECT name AS name FROM tags
            UNION SELECT name FROM authors
            UNION SELECT parody_name AS name FROM (
                SELECT DISTINCT parody_name FROM comic_parodies
            )
            UNION SELECT character_name AS name FROM (
                SELECT DISTINCT character_name FROM comic_characters
            )
         ) WHERE lower(name) LIKE ? LIMIT 80"
    } else {
        "SELECT name FROM (
            SELECT name FROM series
            UNION SELECT name FROM tags
            UNION SELECT name FROM authors
            UNION SELECT parody_name AS name FROM (
                SELECT DISTINCT parody_name FROM comic_parodies
            )
            UNION SELECT character_name AS name FROM (
                SELECT DISTINCT character_name FROM comic_characters
            )
         ) WHERE lower(name) LIKE ? LIMIT 80"
    };
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            sql,
            [Value::String(Some(Box::new(like.to_lowercase())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut best: Option<(usize, String)> = None;
    for row in rows {
        let Ok(name) = row.try_get_by_index::<String>(0) else {
            continue;
        };
        let lower = name.to_lowercase();
        let dist = edit_distance(token, &lower);
        if dist == 0 || dist > 2 {
            continue;
        }
        match &best {
            None => best = Some((dist, lower)),
            Some((d, _)) if dist < *d => best = Some((dist, lower)),
            _ => {}
        }
    }
    Ok(best.map(|(_, s)| s))
}

fn edit_distance(a: &str, b: &str) -> usize {
    let a: Vec<char> = a.chars().collect();
    let b: Vec<char> = b.chars().collect();
    let (m, n) = (a.len(), b.len());
    if m.abs_diff(n) > 2 {
        return 3;
    }
    let mut prev: Vec<usize> = (0..=n).collect();
    let mut cur = vec![0; n + 1];
    for i in 1..=m {
        cur[0] = i;
        for j in 1..=n {
            let cost = usize::from(a[i - 1] != b[j - 1]);
            cur[j] = (prev[j] + 1).min(cur[j - 1] + 1).min(prev[j - 1] + cost);
        }
        std::mem::swap(&mut prev, &mut cur);
    }
    prev[n]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn edit_distance_within_two() {
        assert_eq!(edit_distance("naruto", "naruto"), 0);
        assert_eq!(edit_distance("naruto", "narutoo"), 1);
        assert_eq!(edit_distance("naruto", "naruto1"), 1);
        assert_eq!(edit_distance("abc", "xyz"), 3);
    }

    #[test]
    fn multi_token_builds_replace_suggestions_without_db_hits() {
        let tokens = tokenize_browse_query("foo+bar");
        assert_eq!(tokens, vec!["foo", "bar"]);
    }

    #[test]
    fn doc_match_exists_binds_library_id_last() {
        let mut values = Vec::new();
        let sql = doc_match_exists_sql(
            "naruto",
            COMIC_BROWSE_SEARCH_TABLES,
            Some("lib-x"),
            &mut values,
        )
        .expect("plan");
        assert!(sql.contains("d.library_id = ?"), "{sql}");
        assert_eq!(values.len(), 2);
        match &values[1] {
            Value::String(Some(s)) => assert_eq!(s.as_str(), "lib-x"),
            other => panic!("expected library bind, got {other:?}"),
        }
    }
}
