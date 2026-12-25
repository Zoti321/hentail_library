import 'dart:async';

import 'package:eromi/features/reader/presentation/shell/reader_cover_actions.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/features/reader/domain/read_session_capabilities.dart';
import 'package:eromi/features/reader/domain/read_session_source.dart';
import 'package:eromi/features/reader/domain/read_session_subject.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/cover_command_providers.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/pump_localized_app.dart';

class _Reader extends ReaderViewModel {
  @override
  Future<ReaderUiState> build(ReaderViewModelKey key) async => ReaderUiState(
    subject: const ReadSessionSubject(
      sessionKey: 'comic',
      title: 'Comic',
      pageCount: 10,
    ),
    comic: const ReaderComicRef(
      comicId: 'comic',
      path: '/comic.cbz',
      resourceType: ResourceType.cbz,
      pageCount: 10,
      title: 'Comic',
    ),
    capabilities: ReadSessionCapabilities.from(
      const ComicReadSessionSource('comic'),
    ),
    currentIndex: 8,
    totalPagesOverride: 10,
  );
}

void main() {
  for (final series in [false, true]) {
    testWidgets(
      'more-menu command keeps the one-based current-page conversion ($series)',
      (tester) async {
        final key = readerViewModelKey('comic');
        final pages = <int>[];
        await pumpLocalizedApp(
          tester,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, child) {
                final state = ref.watch(readerViewModelProvider(key));
                return TextButton(
                  onPressed: !state.hasValue
                      ? null
                      : () {
                          final l10n = context.l10n;
                          if (series) {
                            unawaited(
                              setSeriesCoverFromReader(
                                context,
                                ref,
                                viewKey: key,
                                seriesId: 'series',
                                l10n: l10n,
                              ),
                            );
                          } else {
                            unawaited(
                              setComicCoverFromReader(
                                context,
                                ref,
                                viewKey: key,
                                l10n: l10n,
                              ),
                            );
                          }
                        },
                  child: const Text('more-cover-command'),
                );
              },
            ),
          ),
          overrides: [
            readerViewModelProvider(key).overrideWith(_Reader.new),
            setComicCoverFromPageCommandProvider.overrideWithValue(
              ({
                required String comicId,
                required String path,
                required ResourceType resourceType,
                required int pageIndex,
              }) async => pages.add(pageIndex),
            ),
            setSeriesCoverFromPageCommandProvider.overrideWithValue(
              ({
                required String seriesId,
                required String comicId,
                required String path,
                required ResourceType resourceType,
                required int pageIndex,
              }) async => pages.add(pageIndex),
            ),
          ],
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('more-cover-command'));
        await tester.pumpAndSettle();
        expect(pages, [7]);
      },
    );
  }

  group('readerCoverPageIndex', () {
    test('converts 1-based currentIndex to 0-based page index', () {
      expect(readerCoverPageIndex(1), 0);
      expect(readerCoverPageIndex(10), 9);
    });

    test('never returns a negative index', () {
      expect(readerCoverPageIndex(0), 0);
      expect(readerCoverPageIndex(-5), 0);
    });
  });
}
