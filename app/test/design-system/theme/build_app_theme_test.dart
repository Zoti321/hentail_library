import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_ui/material_ui.dart' as material_ui;

void main() {
  test('reading and catalog text roles retain AA contrast in both themes', () {
    for (final brightness in Brightness.values) {
      for (final seed in [
        kBrandSeedColor,
        colorSchemeSeedForId('teal'),
        const Color(0xFFFF8800),
      ]) {
        final scheme = assembleAppTheme(
          brightness,
          seed: seed,
        ).material.colorScheme;
        final pairs = <(Color, Color)>[
          for (final surface in [
            scheme.surface,
            scheme.surfaceContainerLow,
            scheme.surfaceContainer,
            scheme.surfaceContainerHigh,
          ]) ...[
            (scheme.onSurface, surface),
            (scheme.onSurfaceVariant, surface),
          ],
          (scheme.onPrimary, scheme.primary),
          (scheme.onPrimaryContainer, scheme.primaryContainer),
          (scheme.onSecondaryContainer, scheme.secondaryContainer),
          (scheme.onError, scheme.error),
          (scheme.onErrorContainer, scheme.errorContainer),
        ];
        for (final (foreground, background) in pairs) {
          final a = foreground.computeLuminance();
          final b = background.computeLuminance();
          final contrast = a > b
              ? (a + 0.05) / (b + 0.05)
              : (b + 0.05) / (a + 0.05);
          expect(
            contrast,
            greaterThanOrEqualTo(4.5),
            reason: '$brightness / $seed / $foreground on $background',
          );
        }
      }
    }
  });

  group('buildAppTheme MD3E assembly', () {
    test(
      'both brightnesses and fixed/platform seeds use standard tonalSpot roles',
      () {
        for (final brightness in Brightness.values) {
          for (final seed in [
            kBrandSeedColor,
            colorSchemeSeedForId('teal'),
            const Color(0xFF000000),
            const Color(0xFFFF8800),
          ]) {
            final expected = material_ui.ColorScheme.fromSeed(
              seedColor: seed,
              brightness: brightness,
              dynamicSchemeVariant: material_ui.DynamicSchemeVariant.tonalSpot,
              contrastLevel: material_ui.ContrastLevel.standard,
            );
            final assembled = assembleAppTheme(brightness, seed: seed);
            final actual = assembled.material.colorScheme;
            expect(
              [
                actual.primary,
                actual.onPrimary,
                actual.primaryContainer,
                actual.secondary,
                actual.tertiary,
                actual.surface,
                actual.onSurface,
                actual.outline,
              ],
              [
                expected.primary,
                expected.onPrimary,
                expected.primaryContainer,
                expected.secondary,
                expected.tertiary,
                expected.surface,
                expected.onSurface,
                expected.outline,
              ],
              reason: '$brightness / $seed',
            );
            expect(assembled.m3e.colorScheme.primary, actual.primary);
          }
        }
      },
    );
    test('light primary uses tonalSpot + standard contrast', () {
      final ThemeData theme = buildAppTheme(Brightness.light);
      final Color standardPrimary = material_ui.ColorScheme.fromSeed(
        seedColor: kBrandSeedColor,
        brightness: Brightness.light,
        dynamicSchemeVariant: material_ui.DynamicSchemeVariant.tonalSpot,
        contrastLevel: material_ui.ContrastLevel.standard,
      ).primary;
      final Color fidelityPrimary = material_ui.ColorScheme.fromSeed(
        seedColor: kBrandSeedColor,
        brightness: Brightness.light,
        dynamicSchemeVariant: material_ui.DynamicSchemeVariant.fidelity,
        contrastLevel: material_ui.ContrastLevel.standard,
      ).primary;
      expect(theme.colorScheme.primary, standardPrimary);
      expect(theme.colorScheme.primary, isNot(fidelityPrimary));
    });

    test(
      'Material ThemeData primary matches M3ETheme assembly for same seed',
      () {
        final AssembledAppTheme assembled = assembleAppTheme(Brightness.light);
        expect(
          assembled.material.colorScheme.primary,
          assembled.m3e.colorScheme.primary,
        );
      },
    );

    test('registers layout, semantic, shadow, and motion extensions', () {
      for (final Brightness brightness in <Brightness>[
        Brightness.light,
        Brightness.dark,
      ]) {
        final ThemeData theme = buildAppTheme(brightness);
        expect(theme.extension<AppThemeTokens>(), isNotNull);
        expect(theme.extension<ReaderColorScheme>(), isNotNull);
        expect(theme.extension<AppShadowTokens>(), isNotNull);
        expect(theme.extension<AppMotionTokens>(), isNotNull);
      }
    });
  });
}
