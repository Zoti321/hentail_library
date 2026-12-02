import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/settings/library_browse_shell_settings_sections.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/ui/l10n/library_display_target_l10n.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../../support/pump_localized_app.dart';
import '../view_models/support/fake_library_browse_shell_preferences_repository.dart';

void main() {
  testWidgets('interface section writes Default library display target', (
    WidgetTester tester,
  ) async {
    final FakeLibraryBrowseShellPreferencesRepository preferences =
        FakeLibraryBrowseShellPreferencesRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
          preferences,
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(libraryBrowseShellPreferencesProvider.future);

    configureTestView(tester, const Size(1200, 900));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: buildLocalizedTestMaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return Scaffold(
                body: ListView(
                  children: libraryBrowseInterfaceSettingsSections(context),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final AppLocalizations l10n = lookupAppLocalizations(const Locale('zh'));
    await tester.tap(find.text(l10n.settingsDefaultLibraryDisplayTargetLabel));
    await tester.pumpAndSettle();
    await tester.tap(
      find
          .text(l10n.libraryDisplayTargetTabLabel(LibraryDisplayTarget.series))
          .last,
    );
    await tester.pumpAndSettle();

    expect(
      container
          .read(libraryBrowseShellPreferencesProvider)
          .requireValue
          .defaultLibraryDisplayTarget,
      LibraryDisplayTarget.series,
    );
  });
}
