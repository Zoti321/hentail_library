//! Browse catalog `query` tokenization (FTS MATCH OR terms; ADR-0068).

/// Split a normalized browse query on `+` and `,`; trim; drop empties.
///
/// No delimiter → one token (whole string). Empty after split → empty vec.
#[must_use]
pub fn tokenize_browse_query(query: &str) -> Vec<&str> {
    query
        .split(['+', ','])
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn single_token_unchanged() {
        assert_eq!(tokenize_browse_query("naruto"), vec!["naruto"]);
    }

    #[test]
    fn splits_on_plus_and_comma() {
        assert_eq!(tokenize_browse_query("a+b"), vec!["a", "b"]);
        assert_eq!(tokenize_browse_query("a,b"), vec!["a", "b"]);
        assert_eq!(tokenize_browse_query("a+ b ,c"), vec!["a", "b", "c"]);
    }

    #[test]
    fn drops_empty_segments() {
        assert!(tokenize_browse_query("++,").is_empty());
        assert_eq!(tokenize_browse_query("a,+b"), vec!["a", "b"]);
    }
}
