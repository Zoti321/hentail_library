import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';

import '../../widgetbook/hosts/md3e_image_set_detail_page_lab_host.dart';
import '../support/pump_localized_app.dart';

void main() {
  testWidgets('loading lab stays on the progress indicator', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const ImageSetDetailPageLabHost(loading: true),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });

  testWidgets('empty lab shows the no-images state', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const ImageSetDetailPageLabHost(
        images: <ImageSetImage>[],
        artworks: <ImageSetArtwork>[],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('该图集没有图片'), findsOneWidget);
  });

  testWidgets('artwork card shows page-count subtitle', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const ImageSetDetailPageLabHost(
        artworks: <ImageSetArtwork>[
          ImageSetArtwork(
            artworkId: 'lab-multi',
            title: 'Multi page',
            pageImageIds: <String>['a1', 'a2'],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Multi page'), findsOneWidget);
    expect(find.text('2 页'), findsOneWidget);
    expect(find.byType(ComicCatalogCardShell), findsOneWidget);
  });
}
