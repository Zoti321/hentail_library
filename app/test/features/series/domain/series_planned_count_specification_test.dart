import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/features/series/domain/series_planned_count_specification.dart';
import 'package:test/test.dart';

void main() {
  group('SeriesPlannedCountSpecification.parse', () {
    test('blank text is absent', () {
      expect(
        SeriesPlannedCountSpecification.parse('  '),
        isA<SeriesPlannedCountAbsent>(),
      );
    });

    test('positive in-range text is a value', () {
      expect(
        SeriesPlannedCountSpecification.parse('12'),
        isA<SeriesPlannedCountValue>().having(
          (SeriesPlannedCountValue v) => v.value,
          'value',
          12,
        ),
      );
      expect(
        SeriesPlannedCountSpecification.parse('2147483647'),
        isA<SeriesPlannedCountValue>().having(
          (SeriesPlannedCountValue v) => v.value,
          'value',
          maxSeriesTotalCount,
        ),
      );
    });

    test('non-integer or non-positive text is invalid', () {
      for (final String raw in <String>['abc', '0', '-1', '1.5']) {
        expect(
          SeriesPlannedCountSpecification.parse(raw),
          isA<SeriesPlannedCountInvalid>().having(
            (SeriesPlannedCountInvalid v) => v.exceedsMax,
            'exceedsMax',
            isFalse,
          ),
        );
      }
    });

    test('above max is invalid with exceedsMax', () {
      expect(
        SeriesPlannedCountSpecification.parse('2147483648'),
        isA<SeriesPlannedCountInvalid>().having(
          (SeriesPlannedCountInvalid v) => v.exceedsMax,
          'exceedsMax',
          isTrue,
        ),
      );
    });
  });

  group('SeriesPlannedCountSpecification.errorMessage', () {
    test('maps invalid reasons to field copy', () {
      expect(
        SeriesPlannedCountSpecification.errorMessage(
          const SeriesPlannedCountInvalid(),
        ),
        '漫画总数须为正整数，留空表示不设置',
      );
      expect(
        SeriesPlannedCountSpecification.errorMessage(
          const SeriesPlannedCountInvalid(exceedsMax: true),
        ),
        '漫画总数不能超过 $maxSeriesTotalCount',
      );
      expect(
        SeriesPlannedCountSpecification.errorMessage(
          const SeriesPlannedCountAbsent(),
        ),
        isNull,
      );
      expect(
        SeriesPlannedCountSpecification.errorMessage(
          const SeriesPlannedCountValue(3),
        ),
        isNull,
      );
    });
  });
}
