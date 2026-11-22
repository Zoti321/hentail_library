import 'package:flutter/material.dart';

/// Renders an FTS snippet that uses `<<` / `>>` hit markers from core.
class BrowseSearchSnippetText extends StatelessWidget {
  const BrowseSearchSnippetText({
    super.key,
    required this.snippet,
    this.style,
    this.maxLines = 2,
  });

  final String snippet;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final TextStyle base =
        style ?? Theme.of(context).textTheme.bodySmall ?? const TextStyle();
    final TextStyle hitStyle = base.copyWith(
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.primary,
    );
    return Text.rich(
      TextSpan(children: _spans(snippet, base, hitStyle)),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }

  static List<InlineSpan> _spans(
    String raw,
    TextStyle base,
    TextStyle hitStyle,
  ) {
    final List<InlineSpan> out = <InlineSpan>[];
    var rest = raw;
    while (rest.isNotEmpty) {
      final int start = rest.indexOf('<<');
      if (start < 0) {
        out.add(TextSpan(text: rest, style: base));
        break;
      }
      if (start > 0) {
        out.add(TextSpan(text: rest.substring(0, start), style: base));
      }
      final int end = rest.indexOf('>>', start + 2);
      if (end < 0) {
        out.add(TextSpan(text: rest.substring(start), style: base));
        break;
      }
      out.add(
        TextSpan(text: rest.substring(start + 2, end), style: hitStyle),
      );
      rest = rest.substring(end + 2);
    }
    return out;
  }
}
