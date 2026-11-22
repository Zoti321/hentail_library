//! Compile browse keyword into FTS5 MATCH and/or substring predicates.
//!
//! FTS5 `tokenize='trigram'` only indexes / matches runs of **≥ 3** characters.
//! Shorter tokens (typical CJK tags like「巨乳」「群交」) must use `instr` on
//! `*_search_doc` text columns or they silently match nothing.

use crate::util::tokenize_browse_query;

/// Trigram tokenizer minimum character length (SQLite FTS5).
pub const TRIGRAM_MIN_CHARS: usize = 3;

/// Escape a token for use inside an FTS5 double-quoted phrase.
#[must_use]
pub fn escape_fts_token(token: &str) -> String {
    token.replace('"', "\"\"")
}

/// Planned browse match: long tokens → FTS MATCH; short tokens → doc substring.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BrowseMatchPlan {
    /// FTS5 MATCH expression (`"a" OR "b"`), only tokens with ≥ [`TRIGRAM_MIN_CHARS`].
    pub fts_match: Option<String>,
    /// Lowercased tokens shorter than [`TRIGRAM_MIN_CHARS`] (substring search).
    pub substrings: Vec<String>,
}

impl BrowseMatchPlan {
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.fts_match.is_none() && self.substrings.is_empty()
    }
}

/// Classify a normalized (trim + lower) browse keyword into FTS vs substring tokens.
///
/// Returns `None` when tokenization yields nothing (caller should fail closed).
#[must_use]
pub fn plan_browse_match(normalized: &str) -> Option<BrowseMatchPlan> {
    let tokens = tokenize_browse_query(normalized);
    if tokens.is_empty() {
        return None;
    }
    let mut fts_parts: Vec<String> = Vec::new();
    let mut substrings: Vec<String> = Vec::new();
    for token in tokens {
        if token.chars().count() < TRIGRAM_MIN_CHARS {
            substrings.push(token.to_string());
        } else {
            fts_parts.push(format!("\"{}\"", escape_fts_token(token)));
        }
    }
    Some(BrowseMatchPlan {
        fts_match: if fts_parts.is_empty() {
            None
        } else {
            Some(fts_parts.join(" OR "))
        },
        substrings,
    })
}

/// Build `MATCH` query from a normalized (trim + lower) browse keyword.
///
/// Only includes tokens with ≥ [`TRIGRAM_MIN_CHARS`] characters. Short-only
/// queries return `None` (use [`plan_browse_match`] for substring fallback).
#[must_use]
pub fn build_fts_match_query(normalized: &str) -> Option<String> {
    plan_browse_match(normalized)?.fts_match
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn single_token_quoted() {
        assert_eq!(
            build_fts_match_query("naruto").as_deref(),
            Some("\"naruto\"")
        );
    }

    #[test]
    fn plus_and_comma_or() {
        assert_eq!(
            build_fts_match_query("a+b").as_deref(),
            Some("\"a\" OR \"b\"")
        );
        assert_eq!(
            build_fts_match_query("a,b").as_deref(),
            Some("\"a\" OR \"b\"")
        );
    }

    #[test]
    fn escapes_quotes() {
        assert_eq!(
            build_fts_match_query("a\"b").as_deref(),
            Some("\"a\"\"b\"")
        );
    }

    #[test]
    fn cjk_phrase_quoted() {
        assert_eq!(
            build_fts_match_query("偶像大师").as_deref(),
            Some("\"偶像大师\"")
        );
    }

    #[test]
    fn delimiter_only_is_none() {
        assert_eq!(build_fts_match_query("++,"), None);
        assert!(plan_browse_match("++,").is_none());
    }

    #[test]
    fn short_cjk_tag_is_substring_not_fts() {
        let plan = plan_browse_match("群交").expect("plan");
        assert!(plan.fts_match.is_none());
        assert_eq!(plan.substrings, vec!["群交".to_string()]);
        assert_eq!(build_fts_match_query("群交"), None);
    }

    #[test]
    fn mixed_short_and_long_tokens() {
        let plan = plan_browse_match("群交+偶像大师").expect("plan");
        assert_eq!(plan.fts_match.as_deref(), Some("\"偶像大师\""));
        assert_eq!(plan.substrings, vec!["群交".to_string()]);
    }
}
