//! FTS5 snippet helpers for browse cards.

use sea_orm::{ConnectionTrait, Statement, Value};
use std::collections::HashMap;

use crate::db::map_db_err;
use crate::error::HentaiError;
use crate::search::build_fts_match_query;

/// Load best-column snippets for comic ids under the given browse keyword.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn comic_snippets_for_ids(
    db: &impl ConnectionTrait,
    comic_ids: &[String],
    query: &str,
) -> Result<HashMap<String, String>, HentaiError> {
    snippets_for_ids(
        db,
        comic_ids,
        query,
        "comic_id",
        "comic_search_doc",
        "comic_search_fts",
    )
    .await
}

/// Performs the snippets for IDs.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn series_snippets_for_ids(
    db: &impl ConnectionTrait,
    series_ids: &[String],
    query: &str,
) -> Result<HashMap<String, String>, HentaiError> {
    snippets_for_ids(
        db,
        series_ids,
        query,
        "series_id",
        "series_search_doc",
        "series_search_fts",
    )
    .await
}

async fn snippets_for_ids(
    db: &impl ConnectionTrait,
    ids: &[String],
    query: &str,
    id_col: &str,
    doc_table: &str,
    fts_table: &str,
) -> Result<HashMap<String, String>, HentaiError> {
    let mut out = HashMap::new();
    let Some(match_q) = build_fts_match_query(&query.trim().to_lowercase()) else {
        return Ok(out);
    };
    if ids.is_empty() {
        return Ok(out);
    }
    let placeholders = ids.iter().map(|_| "?").collect::<Vec<_>>().join(",");
    let mut values: Vec<Value> = vec![Value::String(Some(Box::new(match_q)))];
    for id in ids {
        values.push(Value::String(Some(Box::new(id.clone()))));
    }
    // JOIN fts so snippet() resolves; column -1 → best-matching indexed field.
    let sql = format!(
        "SELECT d.{id_col}, snippet({fts_table}, -1, '<<', '>>', '…', 24)
         FROM {fts_table}
         JOIN {doc_table} d ON d.rowid = {fts_table}.rowid
         WHERE {fts_table} MATCH ?
         AND d.{id_col} IN ({placeholders})"
    );
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            sql,
            values,
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    for row in rows {
        let Ok(id) = row.try_get_by_index::<String>(0) else {
            continue;
        };
        let Ok(snip) = row.try_get_by_index::<String>(1) else {
            continue;
        };
        if !snip.is_empty() {
            out.insert(id, snip);
        }
    }
    Ok(out)
}
