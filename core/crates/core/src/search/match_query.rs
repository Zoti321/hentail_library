//! Compile browse keyword into an FTS5 MATCH expression (trigram, token OR).

use crate::util::tokenize_browse_query;

/// Escape a token for use inside an FTS5 double-quoted phrase.
#[must_use]
pub fn escape_fts_token(token: &str) -> String {
    token.replace('"', "\"\"")
}

/// Build `MATCH` query from a normalized (trim + lower) browse keyword.
///
/// Tokens split on `+` / `,` are OR-combined as quoted phrases.
#[must_use]
pub fn build_fts_match_query(normalized: &str) -> Option<String> {
    let tokens = tokenize_browse_query(normalized);
    if tokens.is_empty() {
        return None;
    }
    let parts: Vec<String> = tokens
        .into_iter()
        .map(|t| format!("\"{}\"", escape_fts_token(t)))
        .collect();
    Some(parts.join(" OR "))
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
}
