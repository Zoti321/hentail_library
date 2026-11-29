import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';

import '../../widgetbook/hosts/md3e_image_set_artwork_detail_lab_host.dart';
import '../support/pump_localized_app.dart';

void main() {
  for (final Size size in <Size>[const Size(1200, 900), const Size(480, 900)]) {
    testWidgets('lab host renders without errors at ${size.width.toInt()}px', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpLocalizedApp(
        tester,
        home: const ImageSetArtworkDetailPageLabHost(
          facets: ImageSetArtworkFacets(tags: <String>['tag-a']),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Lab artwork'), findsWidgets);
    });
  }
}
