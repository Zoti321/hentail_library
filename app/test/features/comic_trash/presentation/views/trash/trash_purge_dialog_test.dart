import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/features/comic_trash/presentation/views/trash/trash_purge_dialog.dart';
import 'package:hentai_library/features/comic_trash/domain/comic_purge_strategy.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../../../support/pump_app.dart';

M3EButton _confirmButton(WidgetTester tester, String label) =>
    tester.widget<M3EButton>(find.widgetWithText(M3EButton, label));

PurgeImpactPreview _impact({
  int local = 1,
  int remote = 0,
  int localBytesKnown = 2048,
  int localUnknownSizeCount = 0,
  List<String> samplePaths = const <String>['/lib/a.cbz'],
  int? affectedTotal,
  bool sizeFromPartialLoad = false,
}) {
  final int total = affectedTotal ?? local + remote;
  return PurgeImpactPreview(
    counts: (local: local, remote: remote),
    localBytesKnown: localBytesKnown,
    localUnknownSizeCount: localUnknownSizeCount,
    samplePaths: samplePaths,
    affectedTotal: total,
    pathsTruncated: total > samplePaths.length,
    sizeFromPartialLoad: sizeFromPartialLoad,
  );
}

Future<void> _pumpDialog(
  WidgetTester tester, {
  required PurgeImpactPreview impact,
  String? title,
  Locale locale = const Locale('zh'),
}) async {
  await pumpApp(
    tester,
    locale: locale,
    home: Scaffold(
      body: TrashPurgeConfirmDialog(title: title, impact: impact),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final AppLocalizations zh = lookupAppLocalizations(const Locale('zh'));

  testWidgets('local purge requires acknowledgement before confirm', (
    WidgetTester tester,
  ) async {
    await _pumpDialog(
      tester,
      title: '本子A',
      impact: _impact(local: 1, remote: 0),
    );

    expect(find.text('我了解磁盘上的资源将被永久删除'), findsOneWidget);
    expect(_confirmButton(tester, zh.trashPurge).onPressed, isNull);

    await tester.tap(find.byType(M3ECheckbox));
    await tester.pumpAndSettle();

    expect(_confirmButton(tester, zh.trashPurge).onPressed, isNotNull);
  });

  testWidgets(
    'remote purge shows library-only copy and requires acknowledgement',
    (WidgetTester tester) async {
      await _pumpDialog(
        tester,
        locale: const Locale('en'),
        title: 'Remote Comic',
        impact: _impact(
          local: 0,
          remote: 1,
          localBytesKnown: 0,
          samplePaths: const <String>['https://remote/comic'],
        ),
      );

      expect(
        find.textContaining('removed from the library only'),
        findsOneWidget,
      );
      expect(
        find.textContaining('permanently remove them from the library'),
        findsOneWidget,
      );
      expect(find.byType(M3ECheckbox), findsOneWidget);
      final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
      expect(_confirmButton(tester, en.trashPurge).onPressed, isNull);

      await tester.tap(find.byType(M3ECheckbox));
      await tester.pumpAndSettle();

      expect(_confirmButton(tester, en.trashPurge).onPressed, isNotNull);
    },
  );

  testWidgets('mixed batch purge shows both counts and gates on local', (
    WidgetTester tester,
  ) async {
    await _pumpDialog(
      tester,
      impact: _impact(
        local: 2,
        remote: 3,
        samplePaths: const <String>[
          '/lib/a.cbz',
          '/lib/b.cbz',
          '/remote/c',
          '/remote/d',
          '/remote/e',
        ],
      ),
    );

    expect(find.textContaining('2 本本地漫画将永久删除磁盘文件'), findsOneWidget);
    expect(find.textContaining('3 本远程漫画仅从库中移除'), findsOneWidget);
    expect(find.text(zh.comicPurgeImpactSection), findsOneWidget);
    expect(find.textContaining('本地漫画: 2'), findsOneWidget);
    expect(find.textContaining('远程漫画: 3'), findsOneWidget);
    expect(find.textContaining('/lib/a.cbz'), findsOneWidget);
    expect(find.byType(M3ECheckbox), findsOneWidget);
    expect(_confirmButton(tester, zh.trashPurge).onPressed, isNull);
  });

  testWidgets('remote-only batch purge requires acknowledgement', (
    WidgetTester tester,
  ) async {
    await _pumpDialog(
      tester,
      impact: _impact(
        local: 0,
        remote: 4,
        localBytesKnown: 0,
        samplePaths: const <String>['/r1', '/r2', '/r3', '/r4'],
      ),
    );

    expect(find.textContaining('4 本远程漫画'), findsOneWidget);
    expect(find.text('我了解将从库中永久移除，此操作不可撤销'), findsOneWidget);
    expect(find.byType(M3ECheckbox), findsOneWidget);
    expect(_confirmButton(tester, zh.trashPurge).onPressed, isNull);

    await tester.tap(find.byType(M3ECheckbox));
    await tester.pumpAndSettle();

    expect(_confirmButton(tester, zh.trashPurge).onPressed, isNotNull);
  });

  testWidgets('impact preview lists path sample and truncated remainder', (
    WidgetTester tester,
  ) async {
    await _pumpDialog(
      tester,
      impact: _impact(
        local: 3,
        remote: 0,
        localBytesKnown: 4096,
        localUnknownSizeCount: 1,
        samplePaths: const <String>['/lib/a.cbz', '/lib/b.cbz'],
        affectedTotal: 5,
      ),
    );

    expect(find.text(zh.comicPurgeImpactSection), findsOneWidget);
    expect(find.textContaining('/lib/a.cbz'), findsOneWidget);
    expect(find.textContaining('/lib/b.cbz'), findsOneWidget);
    expect(find.text(zh.comicPurgeImpactPathsMore(3)), findsOneWidget);
    expect(find.textContaining('4.00 KB'), findsOneWidget);
    expect(find.textContaining('1 个大小未知'), findsOneWidget);
  });

  testWidgets('cancel returns false without confirming', (
    WidgetTester tester,
  ) async {
    bool? result;
    await pumpApp(
      tester,
      locale: const Locale('zh'),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) {
            return TextButton(
              onPressed: () async {
                result = await showTrashPurgeConfirmDialog(
                  context: context,
                  impact: _impact(),
                );
              },
              child: const Text('open'),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(M3EDialog), findsOneWidget);
    await tester.tap(find.text(zh.commonCancel));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(find.byType(M3EDialog), findsNothing);
  });
}
