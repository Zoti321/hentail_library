import 'dart:typed_data';

import 'package:eromi/features/comic_metadata/domain/catalog_repository.dart';
import 'package:eromi/features/comic_metadata/public/ui/catalog_editor.dart';
import 'package:eromi/features/comic_metadata/public/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_localized_app.dart';

class _Store implements CatalogRepository {
  CatalogData? saved;
  Uint8List? image;
  @override
  Future<CatalogData> read(CatalogTarget target) async => {
    'version': 'v1',
    'title': 'Book',
    'original': 'Original',
    'preference': 'chinese',
    'has_cover': true,
    'locks': ['original'],
    'tags': <String, Object?>{},
    'aliases': <String>[],
    'authors': [
      {'name': 'Alice', 'role': '原作'},
    ],
  };
  @override
  Future<Uint8List?> cover(CatalogTarget target) async =>
      Uint8List.fromList([1, 2]);
  @override
  Future<void> save(
    CatalogTarget target,
    String version,
    CatalogData patch,
    Uint8List? cover,
  ) async {
    expect(version, 'v1');
    saved = patch;
    image = cover;
  }
}

void main() {
  testWidgets('edit credits, unlock original and restore a broken cover', (
    tester,
  ) async {
    final store = _Store();
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(body: CatalogEditorButton(id: 'c1', series: false)),
      overrides: [catalogRepoProvider.overrideWithValue(store)],
    );
    await tester.tap(find.text('本地资料'));
    await tester.pumpAndSettle();
    expect(find.text('Alice | 原作'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.lock));
    await tester.enterText(find.byKey(const ValueKey('authors')), 'Alice | 作画');
    await tester.ensureVisible(find.text('恢复原封面'));
    await tester.pumpAndSettle();
    expect(find.text('无法读取图片'), findsOneWidget);
    await tester.tap(find.text('恢复原封面'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.saved, {
      'authors': [
        {'name': 'Alice', 'role': '作画'},
      ],
      'locks': {'original': false},
    });
    expect(store.image, isEmpty);
  });
}
