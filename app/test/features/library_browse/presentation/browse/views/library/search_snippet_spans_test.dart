import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/search_snippet_spans.dart';

void main() {
  const TextStyle base = TextStyle(fontSize: 12);
  const TextStyle mark = TextStyle(fontSize: 12, fontWeight: FontWeight.bold);

  test('plainSearchSnippet strips markers', () {
    expect(plainSearchSnippet('a<<bc>>d'), 'abcd');
    expect(plainSearchSnippet(null), isNull);
  });

  test('searchSnippetSpans marks matched segments', () {
    final InlineSpan? span = searchSnippetSpans(
      'pre<<hit>>post',
      baseStyle: base,
      markStyle: mark,
    );
    expect(span, isA<TextSpan>());
    final TextSpan root = span! as TextSpan;
    expect(root.children, isNotNull);
    expect(root.children!.length, 3);
    expect((root.children![0] as TextSpan).text, 'pre');
    expect((root.children![1] as TextSpan).text, 'hit');
    expect((root.children![1] as TextSpan).style?.fontWeight, FontWeight.bold);
    expect((root.children![2] as TextSpan).text, 'post');
  });

  test('searchSnippetSpans returns null for empty', () {
    expect(
      searchSnippetSpans(null, baseStyle: base, markStyle: mark),
      isNull,
    );
  });
}
