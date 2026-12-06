import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/resource_analysis/public/widgets.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage_bars.dart';
import 'package:hentai_library/features/resource_metadata/public/widgets.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgetbook/hosts/resource_metadata_media_preview.dart';
import '../support/pump_localized_app.dart';

void main() {
  for (final config in [
    (
      name: 'desktop-zh-light',
      state: MediaPreviewState.overview,
      size: const Size(1440, 1100),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
    (
      name: 'desktop-en-dark',
      state: MediaPreviewState.overview,
      size: const Size(1440, 1100),
      locale: const Locale('en'),
      brightness: Brightness.dark,
      scale: 1.0,
    ),
    (
      name: 'compact-zh-light',
      state: MediaPreviewState.overview,
      size: const Size(390, 844),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
    (
      name: 'compact-en-large-text',
      state: MediaPreviewState.overview,
      size: const Size(390, 844),
      locale: const Locale('en'),
      brightness: Brightness.dark,
      scale: 2.0,
    ),
    (
      name: 'sharedVolume',
      state: MediaPreviewState.sharedVolume,
      size: const Size(1440, 1200),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
    (
      name: 'volumeFailure',
      state: MediaPreviewState.volumeFailure,
      size: const Size(1440, 1200),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
    (
      name: 'invalidCapacity',
      state: MediaPreviewState.invalidCapacity,
      size: const Size(1440, 1200),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
    (
      name: 'remoteOnly',
      state: MediaPreviewState.remoteOnly,
      size: const Size(1440, 1200),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
    (
      name: 'allUnknown',
      state: MediaPreviewState.allUnknown,
      size: const Size(1440, 1200),
      locale: const Locale('zh'),
      brightness: Brightness.light,
      scale: 1.0,
    ),
  ]) {
    testWidgets('media Widgetbook preview renders ${config.name}', (
      tester,
    ) async {
      configureTestView(tester, config.size);
      const captureDirectory = String.fromEnvironment(
        'MEDIA_CAPTURE_DIRECTORY',
      );
      if (captureDirectory.isNotEmpty) {
        for (final font in [
          (
            family: kAppFontFamily,
            asset: 'assets/fonts/NotoSans-VariableFont_wdth_wght.ttf',
          ),
          (
            family: kAppFontFamilyNotoSansSc,
            asset: 'assets/fonts/NotoSansSC-VariableFont_wght.ttf',
          ),
          (family: 'MaterialIcons', asset: 'fonts/MaterialIcons-Regular.otf'),
          (
            family: 'packages/material_symbols_icons/MaterialSymbolsOutlined',
            asset: 'packages/material_symbols_icons/lib/fonts/MaterialSymbolsOutlined.ttf',
          ),
        ]) {
          await (FontLoader(
            font.family,
          )..addFont(rootBundle.load(font.asset))).load();
        }
      }
      await pumpLocalizedApp(
        tester,
        locale: config.locale,
        theme: assembleAppTheme(
          config.brightness,
          font: appFontSpecForId('notoSans'),
        ).material,
        home: M3ETheme(
          data: assembleAppTheme(
            config.brightness,
            font: appFontSpecForId('notoSans'),
          ).m3e,
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(config.scale)),
              child: RepaintBoundary(
                key: const ValueKey('media-preview-capture'),
                child: ResourceMetadataMediaPreview(state: config.state),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      expect(find.text(l10n.mediaStorageSection), findsOneWidget);
      for (final label in [
        l10n.mediaCatalogEntryCount,
        l10n.mediaResourceCount,
        l10n.mediaFileCount,
        l10n.mediaImagePageCount,
        l10n.mediaCountHelp,
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(
        find.text(
          config.state == MediaPreviewState.remoteOnly
              ? '24.00 GB'
              : config.state == MediaPreviewState.allUnknown
              ? '0 B'
              : '168.00 GB',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          l10n.mediaResourceSizeUnknown(
            config.state == MediaPreviewState.allUnknown ? 1584 : 3,
          ),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      if (config.state == MediaPreviewState.volumeFailure) {
        expect(find.text(l10n.mediaStorageUnavailable), findsOneWidget);
      }
      if (config.state == MediaPreviewState.invalidCapacity) {
        expect(find.text(l10n.mediaStorageCapacityUnavailable), findsOneWidget);
      }
      if (config.state == MediaPreviewState.sharedVolume ||
          config.state == MediaPreviewState.remoteOnly) {
        expect(
          find.descendant(
            of: find.byType(MediaVolumeStorageBars),
            matching: find.byType(LinearProgressIndicator),
          ),
          config.state == MediaPreviewState.sharedVolume
              ? findsOneWidget
              : findsNothing,
        );
      }
      if (captureDirectory.isNotEmpty) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('media-preview-capture')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(captureDirectory).create(recursive: true);
          await File('$captureDirectory/${config.name}.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      if (captureDirectory.isNotEmpty && config.scale > 1) {
        await tester.ensureVisible(find.text('D:'));
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('media-preview-capture')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$captureDirectory/large-text-storage.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      if (config.state == MediaPreviewState.volumeFailure) {
        await tester.ensureVisible(find.text(l10n.mediaStorageRetry));
        await tester.tap(find.text(l10n.mediaStorageRetry));
        await tester.pumpAndSettle();
        expect(find.text(l10n.mediaStorageUnavailable), findsNothing);
      }
      if (captureDirectory.isNotEmpty) {
        final captureTarget = config.scale > 1
            ? l10n.mediaWritingCompletedPercentLabel
            : l10n.mediaWritingNeedsAttention;
        await tester.scrollUntilVisible(
          find.text(captureTarget),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('media-preview-capture')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$captureDirectory/${config.name}-writeback.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final state in [
    MediaPreviewState.empty,
    MediaPreviewState.unchecked,
    MediaPreviewState.checkFailure,
  ]) {
    testWidgets('media Widgetbook $state preserves empty and check feedback', (
      tester,
    ) async {
      configureTestView(tester, const Size(1200, 1000));
      await pumpLocalizedApp(
        tester,
        home: M3ETheme(
          data: assembleAppTheme(Brightness.light).m3e,
          child: ResourceMetadataMediaPreview(state: state),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      if (state == MediaPreviewState.empty) {
        expect(find.text(l10n.mediaStorageEmpty), findsOneWidget);
        expect(find.text('0 B'), findsOneWidget);
      } else if (state == MediaPreviewState.unchecked) {
        expect(find.text(l10n.mediaLastCheckedNever), findsOneWidget);
        await tester.tap(find.text(l10n.mediaCheckAction));
        await tester.pumpAndSettle();
        expect(find.text(l10n.mediaLastCheckedNever), findsNothing);
      } else {
        await tester.tap(find.text(l10n.mediaCheckAction));
        await tester.pumpAndSettle();
        expect(find.text(l10n.mediaCheckFailed), findsOneWidget);
        expect(find.text('168.00 GB'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final config in [
    (
      state: MediaPreviewState.writebackNoLocalLibraries,
      message: (AppLocalizations l10n) => l10n.mediaWritingNoLocalLibraries,
      showLibrarySettings: false,
    ),
    (
      state: MediaPreviewState.writebackNoResources,
      message: (AppLocalizations l10n) => l10n.mediaWritingNoResources,
      showLibrarySettings: true,
    ),
    (
      state: MediaPreviewState.writebackAllDisabled,
      message: (AppLocalizations l10n) => l10n.mediaWritingAllDisabled,
      showLibrarySettings: true,
    ),
    (
      state: MediaPreviewState.writebackAllUnsupported,
      message: (AppLocalizations l10n) => l10n.mediaWritingAllUnsupported,
      showLibrarySettings: true,
    ),
  ]) {
    testWidgets('media Widgetbook renders ${config.state.name}', (
      tester,
    ) async {
      configureTestView(tester, const Size(1440, 1100));
      await pumpLocalizedApp(
        tester,
        home: M3ETheme(
          data: assembleAppTheme(Brightness.light).m3e,
          child: ResourceMetadataMediaPreview(state: config.state),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      await tester.scrollUntilVisible(
        find.text(l10n.mediaWritingOverview),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('—'), findsOneWidget);
      expect(find.text(config.message(l10n)), findsOneWidget);
      expect(find.text(l10n.mediaLibrarySettings), findsOneWidget);
      expect(
        find.byType(WritebackSetting),
        config.showLibrarySettings ? findsWidgets : findsNothing,
      );
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text(l10n.mediaWritingOverview),
            matching: find.byType(SettingsSection),
          ),
          matching: find.text(l10n.mediaLibrarySettings),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
