import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/composition/composition_overrides.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/reading_history/domain/reading_history_repository.dart';
import 'package:eromi/features/reading_history/domain/reading_history_section_counts.dart';
import 'package:eromi/features/reading_history/presentation/patterns/history/history_browse_page.dart';
import 'package:eromi/features/reading_history/presentation/patterns/history/history_page_header.dart';
import 'package:eromi/features/reading_history/presentation/widgets/history_list_item.dart';
import 'package:eromi/features/reading_history/public.dart';
import 'package:eromi/shared/domain/models/value_objects/page_request.dart';
import 'package:eromi/shared/domain/models/value_objects/paged_result.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

void main() {
  group('History production page', () {
    testWidgets('compact page shows MD3E header without nav menu', (
      WidgetTester tester,
    ) async {
      await _pumpHistoryPage(tester, viewportWidth: 360);

      expect(tester.takeException(), isNull);
      expect(find.byType(HistoryBrowsePage<HistoryCardItem>), findsOneWidget);
      expect(find.byType(HistoryPageHeader), findsOneWidget);
      expect(find.text('阅读历史'), findsOneWidget);
      expect(find.byIcon(Symbols.menu), findsNothing);
    });

    testWidgets('shows browse shell while initial feed is loading', (
      WidgetTester tester,
    ) async {
      configureTestView(tester, const Size(700, 800));
      final Completer<PagedResult<ReadingHistory>> pageCompleter =
          Completer<PagedResult<ReadingHistory>>();
      final AssembledAppTheme assembled = assembleAppTheme(Brightness.light);
      await pumpLocalizedApp(
        tester,
        theme: assembled.material,
        home: M3ETheme(
          data: assembled.m3e,
          child: const Scaffold(body: HistoryPage()),
        ),
        overrides: <Override>[
          ...bootstrapCompositionOverrides(),
          readingHistoryRepoProvider.overrideWithValue(
            _DeferredReadingHistoryRepo(pageCompleter),
          ),
        ],
      );
      await tester.pump();

      expect(find.byType(HistoryBrowsePage<HistoryCardItem>), findsOneWidget);
      expect(find.byType(HistoryPageHeader), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      pageCompleter.complete(
        PagedResult<ReadingHistory>(
          items: _historyFixtures,
          totalCount: 2,
          page: 1,
          pageSize: 24,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Alpha'), findsOneWidget);
    });

    testWidgets('medium page hides nav menu', (WidgetTester tester) async {
      await _pumpHistoryPage(tester, viewportWidth: 700);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(find.byIcon(Symbols.menu), findsNothing);
    });

    testWidgets('Ctrl+F focuses history search without changing its query', (
      tester,
    ) async {
      await _pumpHistoryPage(tester, viewportWidth: 700);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'Alpha');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      final editor = tester.widget<EditableText>(find.byType(EditableText));
      expect(editor.focusNode.hasFocus, isTrue);
      expect(editor.controller.text, 'Alpha');
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('places summary and search field below header', (
      WidgetTester tester,
    ) async {
      await _pumpHistoryPage(tester, viewportWidth: 700);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(find.textContaining('条记录'), findsOneWidget);
      expect(find.byType(EditableText), findsOneWidget);
      final Offset title = tester.getTopLeft(find.text('阅读历史'));
      final Offset subtitle = tester.getTopLeft(find.textContaining('条记录'));
      expect(subtitle.dy, greaterThan(title.dy));
    });

    testWidgets('filters list by search keyword and clears immediately', (
      WidgetTester tester,
    ) async {
      await _pumpHistoryPage(tester, viewportWidth: 700);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      Finder listTitle(String title) => find.descendant(
        of: find.byType(HistoryListItem),
        matching: find.text(title),
      );

      expect(listTitle('Alpha'), findsOneWidget);
      expect(listTitle('Beta'), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'Alpha');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(listTitle('Alpha'), findsOneWidget);
      expect(listTitle('Beta'), findsNothing);
      expect(find.textContaining('1 个结果'), findsOneWidget);

      await tester.tap(find.byIcon(M3EIcons.close));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(listTitle('Alpha'), findsOneWidget);
      expect(listTitle('Beta'), findsOneWidget);
      expect(find.textContaining('个结果'), findsNothing);
    });

    testWidgets('renders grouped history list items', (
      WidgetTester tester,
    ) async {
      await _pumpHistoryPage(tester, viewportWidth: 700);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      expect(find.textContaining('3/20'), findsOneWidget);
      expect(find.textContaining('2/10'), findsOneWidget);
    });

    testWidgets('production path applies app font on M3E theme', (
      WidgetTester tester,
    ) async {
      await _pumpHistoryPage(tester, viewportWidth: 700);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final M3EThemeData theme = M3ETheme.of(
        tester.element(find.byType(HistoryPageHeader)),
      );
      expect(theme.typeScale.titleMedium.fontFamily, kAppFontFamily);
    });
  });
}

Future<void> _pumpHistoryPage(
  WidgetTester tester, {
  required double viewportWidth,
}) async {
  configureTestView(tester, Size(viewportWidth, 800));

  // Match production [App] builder: ambient M3E already carries app font.
  final AssembledAppTheme assembled = assembleAppTheme(Brightness.light);
  await pumpLocalizedApp(
    tester,
    theme: assembled.material,
    home: M3ETheme(
      data: assembled.m3e,
      child: const Scaffold(body: HistoryPage()),
    ),
    overrides: _historyPageTestOverrides(),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

List<Override> _historyPageTestOverrides() {
  return <Override>[
    ...bootstrapCompositionOverrides(),
    readingHistoryRepoProvider.overrideWithValue(_FakeReadingHistoryRepo()),
  ];
}

final List<ReadingHistory> _historyFixtures = <ReadingHistory>[
  ReadingHistory(
    comicId: 'c1',
    title: 'Alpha',
    lastReadTime: DateTime.fromMillisecondsSinceEpoch(3000),
    pageIndex: 3,
    pageCount: 20,
  ),
  ReadingHistory(
    comicId: 'c2',
    title: 'Beta',
    lastReadTime: DateTime.fromMillisecondsSinceEpoch(2000),
    pageIndex: 2,
    pageCount: 10,
  ),
];

class _DeferredReadingHistoryRepo implements ReadingHistoryRepository {
  _DeferredReadingHistoryRepo(this._pageCompleter);

  final Completer<PagedResult<ReadingHistory>> _pageCompleter;

  @override
  Stream<void> watchHistoryChanges() => const Stream<void>.empty();

  @override
  Future<Map<String, int>> listReadPageIndexes() async => const <String, int>{};

  @override
  Future<PagedResult<ReadingHistory>> fetchHistoryPage(
    PageRequest request, {
    String? keyword,
  }) {
    return _pageCompleter.future;
  }

  @override
  Future<ReadingHistorySectionCounts> fetchSectionCounts({
    String? keyword,
  }) async {
    return ReadingHistorySectionCounts.zero;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReadingHistoryRepo implements ReadingHistoryRepository {
  static List<ReadingHistory> get _all => _historyFixtures;

  @override
  Stream<void> watchHistoryChanges() {
    return const Stream<void>.empty();
  }

  @override
  Future<Map<String, int>> listReadPageIndexes() async => const <String, int>{};

  @override
  Future<PagedResult<ReadingHistory>> fetchHistoryPage(
    PageRequest request, {
    String? keyword,
  }) async {
    final String needle = keyword?.trim().toLowerCase() ?? '';
    final List<ReadingHistory> items = needle.isEmpty
        ? _all
        : _all
              .where(
                (ReadingHistory item) =>
                    item.title.toLowerCase().contains(needle),
              )
              .toList(growable: false);
    return PagedResult<ReadingHistory>(
      items: items,
      totalCount: items.length,
      page: request.page,
      pageSize: request.pageSize,
    );
  }

  @override
  Future<ReadingHistorySectionCounts> fetchSectionCounts({
    String? keyword,
  }) async {
    final PagedResult<ReadingHistory> page = await fetchHistoryPage(
      pageRequest(page: 1, pageSize: 50),
      keyword: keyword,
    );
    return ReadingHistorySectionCounts(
      today: 0,
      yesterday: 0,
      thisWeek: 0,
      thisMonth: 0,
      earlier: page.totalCount,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
