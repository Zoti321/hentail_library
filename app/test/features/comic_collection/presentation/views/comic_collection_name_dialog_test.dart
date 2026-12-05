import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/comic_collection_dialogs.dart';
import 'package:hentai_library/l10n/app_localizations.dart';

void main() {
  testWidgets('name dialog cancel returns null', (WidgetTester tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Builder(
          builder: (BuildContext context) {
            return TextButton(
              onPressed: () async {
                result = await showComicCollectionNameDialog(
                  context: context,
                  title: '新建合集',
                  fieldLabel: '名称',
                  requireNonEmptyName: true,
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
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
