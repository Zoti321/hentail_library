import 'package:eromi/features/reader/domain/read_session.dart';
import 'package:eromi/features/reader/domain/read_session_exceptions.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/shared/domain/models/enums.dart';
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
        foregroundLocalStartedAt: DateTime(2026, 12, 24, 12),
      );
      expect(session.pageIndex, 5);
    });

    test('updatePage rejects non-positive index', () {
      final ReadSession session = ReadSession(
        comic: _comic(),
        initialPageIndex: 1,
        foregroundStartedAt: Duration.zero,
        foregroundLocalStartedAt: DateTime(2026, 12, 24, 12),
      );
      expect(() => session.updatePage(0), throwsA(isA<ReadSessionException>()));
    });

    test('updatePage rejects index above pageCount', () {
      final ReadSession session = ReadSession(
        comic: _comic(pageCount: 5),
        initialPageIndex: 1,
        foregroundStartedAt: Duration.zero,
        foregroundLocalStartedAt: DateTime(2026, 12, 24, 12),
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
        foregroundLocalStartedAt: DateTime(2026, 12, 24, 12),
      );
      session.updatePage(99);
      expect(session.pageIndex, 99);
      expect(() => session.updatePage(0), throwsA(isA<ReadSessionException>()));
    });

    final localStart = DateTime(2026, 12, 24, 12);
    for (final previousSeconds in [0, 6]) {
      test(
        'decreasing clock preserves $previousSeconds seconds toward qualification and pauses',
        () {
          const t0 = Duration(hours: 12);
          final session = ReadSession(
            comic: _comic(),
            initialPageIndex: 2,
            foregroundStartedAt: t0,
            foregroundLocalStartedAt: localStart,
          );
          session.pauseForeground(t0 + Duration(seconds: previousSeconds));
          session.resumeForeground(
            t0 + const Duration(seconds: 20),
            localNow: localStart.add(const Duration(seconds: 20)),
          );
          session.pauseForeground(t0 + const Duration(seconds: 12));
          session.pauseForeground(t0 + const Duration(seconds: 40));
          expect(session.qualifiedDurations, isEmpty);
          session.resumeForeground(
            t0 + const Duration(seconds: 50),
            localNow: localStart.add(const Duration(seconds: 50)),
          );
          session.pauseForeground(t0 + const Duration(seconds: 55));
          if (previousSeconds == 0) {
            expect(session.qualifiedDurations, isEmpty);
          } else {
            expect(session.qualifiedDurations, [
              (
                date: DateTime(2026, 12, 24),
                duration: const Duration(seconds: 6),
              ),
              (
                date: DateTime(2026, 12, 24),
                duration: const Duration(seconds: 5),
              ),
            ]);
          }
        },
      );
    }

    test('foreground qualification spans pauses and acknowledges only reported increments', () {
      const t0 = Duration(hours: 12);
      final session = ReadSession(
        comic: _comic(),
        initialPageIndex: 2,
        foregroundStartedAt: t0,
        foregroundLocalStartedAt: localStart,
      );
      session.pauseForeground(t0 + const Duration(seconds: 6));
      expect(session.qualifiedDurations, isEmpty);
      session.resumeForeground(
        t0 + const Duration(seconds: 10),
        localNow: localStart.add(const Duration(seconds: 10)),
      );
      session.pauseForeground(t0 + const Duration(seconds: 14));
      expect(session.qualifiedDurations, [
        (date: DateTime(2026, 12, 24), duration: const Duration(seconds: 6)),
        (date: DateTime(2026, 12, 24), duration: const Duration(seconds: 4)),
      ]);
      session.acknowledgeDurations(2);
      session.pauseForeground(t0 + const Duration(seconds: 20));
      expect(session.qualifiedDurations, isEmpty);
      session.resumeForeground(
        t0 + const Duration(seconds: 21),
        localNow: localStart.add(const Duration(seconds: 21)),
      );
      session.pauseForeground(t0 + const Duration(seconds: 24));
      expect(session.qualifiedDurations, [
        (date: DateTime(2026, 12, 24), duration: const Duration(seconds: 3)),
      ]);
    });
  });
}
