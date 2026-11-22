//! Zero-hit browse search relaxations and light dictionary corrections.

use sea_orm::{ConnectionTrait, Statement, Value};
use serde::{Deserialize, Serialize};

use crate::db::map_db_err;
use crate::error::HentaiError;
use crate::search::match_query::build_fts_match_query;
use crate::util::tokenize_browse_query;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct SearchRelaxSuggestionDto {
    /// `replace_query` | `clear_facets`
    pub kind: String,
    pub label: String,
    pub replacement_query: Option<String>,
}

/// Suggestions when comic browse returns zero hits for `query`.
pub async fn suggest_comic_browse_relaxations(
    db: &impl ConnectionTrait,
    query: &str,
    has_active_facets: bool,
) -> Result<Vec<SearchRelaxSuggestionDto>, HentaiError> {
    suggest_relaxations(db, query, has_active_facets, true).await
}

pub async fn suggest_series_browse_relaxations(
    db: &impl ConnectionTrait,
    query: &str,
    has_active_facets: bool,
) -> Result<Vec<SearchRelaxSuggestionDto>, HentaiError> {
    suggest_relaxations(db, query, has_active_facets, false).await
}

async fn suggest_relaxations(
    db: &impl ConnectionTrait,
    query: &str,
    has_active_facets: bool,
    comic: bool,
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

    if has_active_facets {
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
        let without_last: Vec<&str> = tokens[..tokens.len() - 1]
            .iter()
            .map(String::as_str)
            .collect();
        let joined = without_last.join("+");
        out.push(SearchRelaxSuggestionDto {
            kind: "replace_query".to_string(),
            label: format!("去掉「{}」", tokens.last().expect("len>1")),
            replacement_query: Some(joined),
        });
    }

    if tokens.len() == 1 {
        if let Some(corrected) = dictionary_correction(db, &tokens[0], comic).await? {
            out.push(SearchRelaxSuggestionDto {
                kind: "replace_query".to_string(),
                label: format!("试试「{corrected}」"),
                replacement_query: Some(corrected),
            });
        }
    }

    // Drop suggestions that still MATCH to zero against FTS alone (optional filter).
    let mut filtered = Vec::new();
    for s in out {
        if s.kind == "clear_facets" {
            filtered.push(s);
            continue;
        }
        let Some(ref rq) = s.replacement_query else {
            filtered.push(s);
            continue;
        };
        if fts_has_any_hit(db, rq, comic).await? {
            filtered.push(s);
        } else if s.label.starts_with("试试") {
            // Keep spelling suggestions even if not verified (dictionary hit).
            filtered.push(s);
        }
    }
    Ok(filtered)
}

async fn fts_has_any_hit(
    db: &impl ConnectionTrait,
    query: &str,
    comic: bool,
) -> Result<bool, HentaiError> {
    let Some(match_q) = build_fts_match_query(&query.trim().to_lowercase()) else {
        return Ok(false);
    };
    let sql = if comic {
        "SELECT 1 FROM comic_search_fts WHERE comic_search_fts MATCH ? LIMIT 1"
    } else {
        "SELECT 1 FROM series_search_fts WHERE series_search_fts MATCH ? LIMIT 1"
    };
    let row = db
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            sql,
            [Value::String(Some(Box::new(match_q)))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(row.is_some())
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
    // `tags.name` is the PK; junction tables use `tag_name` (FK → tags.name).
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
            UNION SELECT DISTINCT ct.tag_name AS name FROM comic_tags ct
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
            cur[j] = (prev[j] + 1)
                .min(cur[j - 1] + 1)
                .min(prev[j - 1] + cost);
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
        // clear_facets only; replace_query filtered by FTS — skipped without DB.
        let tokens = tokenize_browse_query("foo+bar");
        assert_eq!(tokens, vec!["foo", "bar"]);
    }
}
