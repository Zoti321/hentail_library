import 'package:hentai_library/features/reader/presentation/image/page_decode_size_policy.dart';
import 'package:test/test.dart';

void main() {
  group('pageDecodeSizeForSource', () {
    test('production cap remains the accepted 8192 pixel policy', () {
      expect(kReaderPageDecodeMaxEdge, 8192);
    });

    test('invalid dimensions or cap never request a decode size', () {
      for (final input in [
        (width: -1, height: 100, cap: 8192),
        (width: 100, height: 0, cap: 8192),
        (width: 100, height: -1, cap: 8192),
        (width: 100, height: 100, cap: 0),
        (width: 100, height: 100, cap: -1),
      ]) {
        expect(
          pageDecodeSizeForSource(
            sourceWidth: input.width,
            sourceHeight: input.height,
            maxEdge: input.cap,
          ),
          (cacheWidth: null, cacheHeight: null, capped: false),
          reason: '$input',
        );
      }
    });

    test(
      'extreme aspect ratios retain at least one pixel on the short edge',
      () {
        for (final edge in [8193, 1000000000, 2147483647]) {
          expect(pageDecodeSizeForSource(sourceWidth: 1, sourceHeight: edge), (
            cacheWidth: 1,
            cacheHeight: 8192,
            capped: true,
          ));
          expect(pageDecodeSizeForSource(sourceWidth: edge, sourceHeight: 1), (
            cacheWidth: 8192,
            cacheHeight: 1,
            capped: true,
          ));
        }
      },
    );

    test(
      'oversized squares remain square and swapping axes swaps the target',
      () {
        for (final edge in [8193, 16384, 1000000000]) {
          expect(
            pageDecodeSizeForSource(sourceWidth: edge, sourceHeight: edge),
            (cacheWidth: 8192, cacheHeight: 8192, capped: true),
          );
          final portrait = pageDecodeSizeForSource(
            sourceWidth: 401,
            sourceHeight: edge,
          );
          final landscape = pageDecodeSizeForSource(
            sourceWidth: edge,
            sourceHeight: 401,
          );
          expect(portrait.cacheWidth, landscape.cacheHeight);
          expect(portrait.cacheHeight, landscape.cacheWidth);
        }
      },
    );

    test('keeps source resolution when longest edge is within max-edge', () {
      final PageDecodeSize size = pageDecodeSizeForSource(
        sourceWidth: 4096,
        sourceHeight: 6000,
      );

      expect(size.capped, isFalse);
      expect(size.cacheWidth, isNull);
      expect(size.cacheHeight, isNull);
    });

    test('keeps source resolution when longest edge equals max-edge', () {
      final PageDecodeSize size = pageDecodeSizeForSource(
        sourceWidth: kReaderPageDecodeMaxEdge,
        sourceHeight: 1000,
      );

      expect(size.capped, isFalse);
      expect(size.cacheWidth, isNull);
      expect(size.cacheHeight, isNull);
    });

    test('caps proportionally when width is the long edge over max-edge', () {
      final PageDecodeSize size = pageDecodeSizeForSource(
        sourceWidth: 16384,
        sourceHeight: 8192,
      );

      expect(size.capped, isTrue);
      expect(size.cacheWidth, kReaderPageDecodeMaxEdge);
      expect(size.cacheHeight, 4096);
    });

    test('caps proportionally when height is the long edge over max-edge', () {
      final PageDecodeSize size = pageDecodeSizeForSource(
        sourceWidth: 4000,
        sourceHeight: 12000,
      );

      expect(size.capped, isTrue);
      expect(size.cacheWidth, 2731);
      expect(size.cacheHeight, kReaderPageDecodeMaxEdge);
    });

    test('returns uncapped nulls for non-positive dimensions', () {
      final PageDecodeSize size = pageDecodeSizeForSource(
        sourceWidth: 0,
        sourceHeight: 100,
      );

      expect(size.capped, isFalse);
      expect(size.cacheWidth, isNull);
      expect(size.cacheHeight, isNull);
    });

    test('honors an explicit maxEdge override', () {
      final PageDecodeSize size = pageDecodeSizeForSource(
        sourceWidth: 2000,
        sourceHeight: 1000,
        maxEdge: 1000,
      );

      expect(size.capped, isTrue);
      expect(size.cacheWidth, 1000);
      expect(size.cacheHeight, 500);
    });
  });
}
