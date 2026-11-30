import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library/catalog_layout_explainer.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library/library_create_layout_wizard.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../../../support/pump_localized_app.dart';

void main() {
  testWidgets('comic focus marks Comic library as selected and lists both kinds', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: CatalogLayoutExplainer(focus: CatalogLayoutFocus.comic),
        ),
      ),
    );

    expect(find.text('Comic library'), findsOneWidget);
    expect(find.text('Image set library'), findsOneWidget);
    expect(find.text('本次创建'), findsOneWidget);
    expect(find.textContaining('Unclassified resource'), findsWidgets);
  });

  testWidgets('image set focus lists Image set library before Comic library', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: CatalogLayoutExplainer(focus: CatalogLayoutFocus.imageSet),
        ),
      ),
    );

    final double imageSetY = tester.getTopLeft(find.text('Image set library')).dy;
    final double comicY = tester.getTopLeft(find.text('Comic library')).dy;
    expect(imageSetY < comicY, isTrue);
    expect(find.text('本次创建'), findsOneWidget);
  });

  testWidgets('layout wizard continue pops true', (WidgetTester tester) async {
    bool? result;
    await pumpLocalizedApp(
      tester,
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showLibraryCreateLayoutWizard(
                  context: context,
                  focus: CatalogLayoutFocus.imageSet,
                );
              },
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(M3EDialog), findsOneWidget);
    expect(find.text('建库布局说明'), findsOneWidget);

    // Only the dialog's own content scroll view — no nested second scrollbar.
    expect(
      find.descendant(
        of: find.byType(M3EDialog),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('继续填写').last);
    await tester.pumpAndSettle();

    expect(result, isTrue);
  });
}
