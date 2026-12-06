import 'package:flutter/material.dart';

/// Sole owner of FTS snippet mark parsing for library browse cards.
///
/// Builds an [InlineSpan] from an FTS snippet that uses `<<` / `>>` mark pairs.
/// Returns null when [snippet] is null/empty or has no mark pairs (plain text
/// callers should keep using a [String] subtitle).
InlineSpan? searchSnippetSpans(
  String? snippet, {
  required TextStyle baseStyle,
  required TextStyle markStyle,
}) {
  if (snippet == null || snippet.isEmpty) {
    return null;
  }
  if (!snippet.contains('<<')) {
    return TextSpan(text: snippet, style: baseStyle);
  }
  final List<InlineSpan> children = <InlineSpan>[];
  var rest = snippet;
  while (rest.isNotEmpty) {
    final int open = rest.indexOf('<<');
    if (open < 0) {
      children.add(TextSpan(text: rest, style: baseStyle));
      break;
    }
    if (open > 0) {
      children.add(TextSpan(text: rest.substring(0, open), style: baseStyle));
    }
    final int close = rest.indexOf('>>', open + 2);
    if (close < 0) {
      children.add(TextSpan(text: rest.substring(open), style: baseStyle));
      break;
    }
    children.add(
      TextSpan(text: rest.substring(open + 2, close), style: markStyle),
    );
    rest = rest.substring(close + 2);
  }
  return TextSpan(children: children);
}

/// Strips FTS mark delimiters for plain-string surfaces (list meta lines).
String? plainSearchSnippet(String? snippet) {
  if (snippet == null || snippet.isEmpty) {
    return null;
  }
  return snippet.replaceAll('<<', '').replaceAll('>>', '');
}
