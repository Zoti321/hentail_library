import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/reader/domain/auto_play_interval.dart';
import 'package:hentai_library/features/reader/presentation/patterns/reader/reader_page_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../../../support/pump_app.dart';

void main() {
  group('ReaderPageProgress', () {
    testWidgets('large text and long page counts fit a compact viewport', (
      tester,
    ) async {
      await pumpApp(
        tester,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 800),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: ReaderPageProgress(
                  currentPage: 12345,
                  totalPages: 123456,
                  onPageChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final label = find.text('123456');
      final text = tester.renderObject<RenderBox>(label);
      expect(text.size.width, greaterThan(40));
    });

    for (final total in [0, 1]) {
      testWidgets('progress is disabled when totalPages=$total', (
        tester,
      ) async {
        await pumpApp(
          tester,
          home: Scaffold(
            body: ReaderPageProgress(
              currentPage: 1,
              totalPages: total,
              onPageChanged: (_) => fail('unexpected page change'),
            ),
          ),
        );
        final slider = tester.widget<M3ESlider>(find.byType(M3ESlider));
        expect(slider.onChanged, isNull);
        expect(slider.onChangeEnd, isNull);
      });
    }

    testWidgets(
      'onChangeEnd uses last onChanged when callback value is stale',
      (WidgetTester tester) async {
        int? committedPage;
        await pumpApp(
          tester,
          home: Scaffold(
            body: ReaderPageProgress(
              currentPage: 10,
              totalPages: 100,
              onPageChanged: (int page) => committedPage = page,
            ),
          ),
        );

        final M3ESlider slider = tester.widget(find.byType(M3ESlider));
        slider.onChanged!(50);
        await tester.pump();
        // 模拟 M3E 在父级 rebuild 前用旧 widget.value 调 onChangeEnd。
        slider.onChangeEnd!(10);

        expect(committedPage, 50);
      },
    );

    testWidgets('uses flat slider when autoplay is off', (
      WidgetTester tester,
    ) async {
      await pumpApp(
        tester,
        home: Scaffold(
          body: ReaderPageProgress(
            currentPage: 3,
            totalPages: 20,
            onPageChanged: (_) {},
          ),
        ),
      );

      final M3ESlider slider = tester.widget(find.byType(M3ESlider));
      expect(slider.wavy, isFalse);
      expect(slider.divisions, 19);
    });

    testWidgets('uses wavy slider with interval wavelength when autoplay on', (
      WidgetTester tester,
    ) async {
      await pumpApp(
        tester,
        home: Scaffold(
          body: ReaderPageProgress(
            currentPage: 3,
            totalPages: 20,
            onPageChanged: (_) {},
            autoPlayEnabled: true,
            autoPlayIntervalSeconds: 8,
          ),
        ),
      );

      final M3ESlider slider = tester.widget(find.byType(M3ESlider));
      expect(slider.wavy, isTrue);
      expect(slider.wavelength, readerAutoPlaySliderWavelength(8));
      expect(slider.amplitude, 1);
      expect(slider.divisions, 19);
    });

    testWidgets('divisions is null when totalPages <= 1', (
      WidgetTester tester,
    ) async {
      await pumpApp(
        tester,
        home: Scaffold(
          body: ReaderPageProgress(
            currentPage: 1,
            totalPages: 1,
            onPageChanged: (_) {},
          ),
        ),
      );

      final M3ESlider slider = tester.widget(find.byType(M3ESlider));
      expect(slider.divisions, isNull);
    });
  });
}
