import 'package:hentai_library/features/reader/domain/read_session.dart';
import 'package:hentai_library/features/reader/domain/read_session_exceptions.dart';
import 'package:hentai_library/features/reader/domain/reader_comic_ref.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:test/test.dart';

ReaderComicRef _comic({int pageCount = 10}) {
  return ReaderComicRef(
    comicId: 'c1',
    path: '/tmp/c1',
    resourceType: ResourceType.zip,
    title: 'T',
    pageCount: pageCount,
  );
}

void main() {
  group('ReadSession', () {
    test('clamps initial page to pageCount', () {
      final ReadSession session = ReadSession(
        comic: _comic(pageCount: 5),
        initialPageIndex: 99,
        foregroundStartedAt: Duration.zero,
      );
      expect(session.pageIndex, 5);
    });

    test('updatePage rejects non-positive index', () {
      final ReadSession session = ReadSession(
        comic: _comic(),
        initialPageIndex: 1,
        foregroundStartedAt: Duration.zero,
      );
      expect(() => session.updatePage(0), throwsA(isA<ReadSessionException>()));
    });

    test('updatePage rejects index above pageCount', () {
      final ReadSession session = ReadSession(
        comic: _comic(pageCount: 5),
        initialPageIndex: 1,
        foregroundStartedAt: Duration.zero,
      );
      expect(() => session.updatePage(6), throwsA(isA<ReadSessionException>()));
      session.updatePage(5);
      expect(session.pageIndex, 5);
    });

    test('updatePage with pageCount 0 only enforces 1-based', () {
      final ReadSession session = ReadSession(
        comic: _comic(pageCount: 0),
        initialPageIndex: 1,
        foregroundStartedAt: Duration.zero,
      );
      session.updatePage(99);
      expect(session.pageIndex, 99);
      expect(() => session.updatePage(0), throwsA(isA<ReadSessionException>()));
    });

    for (final previousSeconds in [0, 6]) {
      test(
        'decreasing clock input preserves $previousSeconds accrued seconds and pauses',
        () {
          const t0 = Duration(hours: 12);
          final session = ReadSession(
            comic: _comic(),
            initialPageIndex: 2,
            foregroundStartedAt: t0,
          );
          session.pauseForeground(t0 + Duration(seconds: previousSeconds));
          session.resumeForeground(t0 + const Duration(seconds: 20));
          session.pauseForeground(t0 + const Duration(seconds: 12));

          expect(
            session.takeForegroundElapsed(t0 + const Duration(seconds: 40)),
            Duration(seconds: previousSeconds),
          );
          session.resumeForeground(t0 + const Duration(seconds: 50));
          expect(
            session.takeForegroundElapsed(t0 + const Duration(seconds: 55)),
            const Duration(seconds: 5),
          );
        },
      );
    }

    test('foreground accrual pauses and takes elapsed', () {
      const Duration t0 = Duration(hours: 12);
      final ReadSession session = ReadSession(
        comic: _comic(),
        initialPageIndex: 2,
        foregroundStartedAt: t0,
      );
      session.pauseForeground(t0 + const Duration(seconds: 5));
      session.resumeForeground(t0 + const Duration(seconds: 10));
      final Duration elapsed = session.takeForegroundElapsed(
        t0 + const Duration(seconds: 13),
      );
      expect(elapsed, const Duration(seconds: 8));
      expect(
        session.takeForegroundElapsed(t0 + const Duration(seconds: 20)),
        Duration.zero,
      );
    });
  });
}
