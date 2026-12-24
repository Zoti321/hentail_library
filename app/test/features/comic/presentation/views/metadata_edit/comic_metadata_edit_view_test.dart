import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/comic/presentation/views/metadata_edit/comic_metadata_edit_page.dart';
import 'package:eromi/features/comic/domain/comic.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/features/comic/presentation/patterns/metadata_edit/comic_metadata_edit_form.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/features/publication_date_recognition/public.dart';

import '../../../../../support/pump_localized_app.dart';
import '../../../../../support/recognition_dialog_fixtures.dart'
    show FakeRecognitionGateway;

void main() {
  testWidgets('language selection replaces unknown values and can be cleared', (
    WidgetTester tester,
  ) async {
    configureTestView(tester, const Size(1200, 1000));
    await pumpLocalizedApp(
      tester,
      overrides: [
        publicationRecognitionGatewayProvider.overrideWithValue(
          FakeRecognitionGateway(),
        ),
      ],
      home: Scaffold(
        body: ComicMetadataEditFormLayout(
          comic: Comic.restore(
            comicId: 'language',
            path: '/language.cbz',
            resourceType: ResourceType.cbz,
            resourceSize: 1,
            createdAt: DateTime.utc(2026),
            lastUpdatedAt: DateTime.utc(2026),
            title: 'Language',
            pageCount: 1,
            languages: <String>['Esperanto'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ComicMetadataEditForm)),
    );
    expect(
      tester
          .widget<ComicMetadataEditForm>(find.byType(ComicMetadataEditForm))
          .draft
          .languages,
      <String>['Esperanto'],
    );
    await tester.ensureVisible(find.text(l10n.comicLanguageJapanese));
    await tester.tap(find.text(l10n.comicLanguageJapanese));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ComicMetadataEditForm>(find.byType(ComicMetadataEditForm))
          .draft
          .languages,
      <String>['Japanese'],
    );
    await tester.tap(find.text(l10n.comicLanguageChinese).first);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ComicMetadataEditForm>(find.byType(ComicMetadataEditForm))
          .draft
          .languages,
      <String>['Chinese'],
    );
    await tester.tap(find.text(l10n.comicLanguageChinese).first);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ComicMetadataEditForm>(find.byType(ComicMetadataEditForm))
          .draft
          .languages,
      isEmpty,
    );
    // Recognition selection edits only the date on the latest form draft,
    // retaining changes made after the assistant was first built.
    final assist = tester.widget<PublicationDateRecognitionAssist>(
      find.byType(PublicationDateRecognitionAssist),
    );
    assist.onDateSelected(DateTime.utc(2024, 2, 29));
    await tester.pumpAndSettle();
    final selectedDraft = tester
        .widget<ComicMetadataEditForm>(find.byType(ComicMetadataEditForm))
        .draft;
    expect(selectedDraft.publishedLabel, '2024-02-29');
    expect(selectedDraft.title, 'Language');
    expect(selectedDraft.languages, isEmpty);
  });

  testWidgets('comic metadata edit view shows comic title field', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime now = DateTime.utc(2026, 1, 1);
    await pumpLocalizedApp(
      tester,
      overrides: [
        publicationRecognitionGatewayProvider.overrideWithValue(
          FakeRecognitionGateway(),
        ),
      ],
      home: Scaffold(
        body: ComicMetadataEditFormLayout(
          comic: Comic.restore(
            comicId: 'c1',
            path: '/tmp/c1.cbz',
            resourceType: ResourceType.cbz,
            resourceSize: 1,
            createdAt: now,
            lastUpdatedAt: now,
            title: 'Title',
            pageCount: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Title'), findsOneWidget);
  });
}
