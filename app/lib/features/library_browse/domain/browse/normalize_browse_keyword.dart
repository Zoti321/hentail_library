/// Trim browse keyword (title/name or tag fuzzy query); blank → `''`.
///
/// Does not strip `+` / `,` — Rust catalog `query` tokenizes those as OR terms.
String normalizeBrowseKeyword(String? raw) => (raw ?? '').trim();
