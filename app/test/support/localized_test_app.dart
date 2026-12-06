import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/l10n/app_localizations.dart';

/// Applies zh (or [locale]) AppLocalizations delegates to a [MaterialApp].
///
/// Prefer [pumpLocalizedApp] from `pump_localized_app.dart` for new widget tests.
/// Spread these onto an existing MaterialApp only when a custom shell is required.
({
  List<LocalizationsDelegate<dynamic>> delegates,
  List<Locale> locales,
  Locale locale,
})
localizedTestAppConfig({Locale locale = const Locale('zh')}) {
  return (
    delegates: <LocalizationsDelegate<dynamic>>[
      ...AppLocalizations.localizationsDelegates,
      ...materialLocalizationsDelegates,
    ],
    locales: AppLocalizations.supportedLocales,
    locale: locale,
  );
}
