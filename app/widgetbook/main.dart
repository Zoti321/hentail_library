import 'package:flutter/material.dart';
import 'package:eromi/composition/window_composition.dart';
import 'package:widgetbook/widgetbook.dart';

import 'catalog/widgetbook_directories.dart';
import 'shell/md3e_viewports.dart';
import 'shell/md3e_widgetbook_app.dart';
import 'shell/md3e_widgetbook_theme_addon.dart';
import 'shell/md3e_widgetbook_localizations.dart';

import 'package:eromi/l10n/app_localizations.dart';

/// Dev-only MD3E Lab catalog (not wired to production [go_router]).
///
/// Run: `flutter run -t widgetbook/main.dart`
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configurePreviewWindow();
  // Lab use cases supply isolated ProviderScopes; Widgetbook itself reads no providers.
  // ignore: riverpod_lint/missing_provider_scope
  runApp(
    AppWindowHost(
      child: Widgetbook(
        directories: buildWidgetbookDirectories(),
        appBuilder: md3eWidgetbookAppBuilder,
        addons: <WidgetbookAddon<dynamic>>[
          buildMd3eWidgetbookThemeAddon(),
          ViewportAddon(buildMd3eWidgetbookViewports()),
          TextScaleAddon(min: 1, max: 2, divisions: 4),
          LocalizationAddon(
            locales: AppLocalizations.supportedLocales,
            localizationsDelegates: md3eWidgetbookLocalizationsDelegates,
            initialLocale: const Locale('zh'),
          ),
        ],
      ),
    ),
  );
}
