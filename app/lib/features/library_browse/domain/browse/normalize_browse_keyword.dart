/// Trim browse title/name keyword; blank or whitespace-only becomes `''`.
String normalizeBrowseKeyword(String? raw) {
  final String trimmed = (raw ?? '').trim();
  return trimmed;
}
