/// Zero-hit browse keyword relaxation from core FTS (ADR-0068).
class BrowseSearchSuggestion {
  const BrowseSearchSuggestion({
    required this.kind,
    required this.label,
    this.replacementQuery,
  });

  /// `replace_query` | `clear_facets`
  final String kind;
  final String label;
  final String? replacementQuery;
}
