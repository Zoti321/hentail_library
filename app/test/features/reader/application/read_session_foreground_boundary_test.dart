import 'dart:async';

import 'package:hentai_library/features/reader/application/manage_read_session_use_case.dart';
import 'package:hentai_library/features/reader/application/open_read_session_use_case.dart';
import 'package:hentai_library/features/reader/domain/read_session_capabilities.dart';
import 'package:hentai_library/features/reader/domain/read_session_source.dart';
import 'package:hentai_library/features/reader/domain/reader_comic_ref.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:test/test.dart';

class _UnusedOpenReadSession implements OpenReadSessionUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected reader I/O: ${invocation.memberName}');
}

ReaderComicRef _comic(String id) => ReaderComicRef(
  comicId: id,
  path: '/$id',
  resourceType: ResourceType.zip,
  title: id,
  pageCount: 10,
);

void main() {
  for (final targetComicId in <String?>[null, 'c1', 'c2']) {
    final replaceSession = targetComicId != null;
    test(
      '${replaceSession ? 'replacing with $targetComicId' : 'ending'} a session stops foreground time before queued progress writes',
      () async {
        var elapsed = Duration.zero;
        final progressStarted = Completer<void>();
        final progressRelease = Completer<void>();
        final elapsedReports = <Duration>[];
        final activityPages = <int>[];
        var progressCalls = 0;
        final coordinator = ManageReadSessionUseCase(
          openReadSession: _UnusedOpenReadSession(),
          elapsedNow: () => elapsed,
          recordProgress:
              ({
                required comicId,
                required title,
                required lastReadTime,
                required pageIndex,
              }) async {
                if (++progressCalls == 2) {
                  progressStarted.complete();
                  await progressRelease.future;
                }
              },
          recordActivity:
              ({
                required comicId,
                required incognito,
                required foregroundElapsed,
                required pageIndex,
                required pageCount,
              }) async {
                elapsedReports.add(foregroundElapsed);
                activityPages.add(pageIndex);
              },
        );
        final capabilities = ReadSessionCapabilities.from(
          ComicReadSessionSource('c1'),
        );
        await coordinator.beginReadSession(
          capabilities: capabilities,
          comic: _comic('c1'),
        );
        elapsed += const Duration(seconds: 12);
        coordinator.updatePage(10);
        // An already accepted flush delays the lifecycle's final write too.
        final pendingFlush = coordinator.flushProgress();
        await progressStarted.future;
        final closing = replaceSession
            ? coordinator.beginReadSession(
                capabilities: capabilities,
                comic: _comic(targetComicId),
                initialPageIndex: 3,
              )
            : coordinator.endSession();
        elapsed += const Duration(seconds: 30);
        progressRelease.complete();
        await pendingFlush;
        await closing;

        expect(elapsedReports, [const Duration(seconds: 12)]);
        expect(activityPages, [10]);
        expect(coordinator.hasActiveSession, replaceSession);
        if (replaceSession) {
          elapsed += const Duration(seconds: 5);
          await coordinator.endSession();
          expect(elapsedReports.last, const Duration(seconds: 5));
          expect(activityPages, [10, 3]);
        }
      },
    );
  }
}
