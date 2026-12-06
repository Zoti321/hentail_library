import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/age_browsing_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/public/ui/library_browse_shell_settings_sections.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/app_settings/presentation/lab/lab_settings_provider_overrides.dart';
import 'package:hentai_library/features/app_settings/presentation/lab/lab_settings_sections.dart';
import 'package:hentai_library/features/app_settings/presentation/patterns/settings/settings_catalog.dart';
import 'package:hentai_library/features/app_settings/presentation/views/settings_page/settings_page_body.dart';

/// Lab / Widgetbook：生产 sections + in-memory [settingsProvider]；阅读 / 元数据备份仍为 mock。
class SettingsPageLabHost extends StatefulWidget {
  const SettingsPageLabHost({
    super.key,
    this.initialCategory = SettingsCategory.appearance,
    this.initialLabState = const SettingsLabState(),
    this.onBack,
  });

  final SettingsCategory initialCategory;
  final SettingsLabState initialLabState;
  final VoidCallback? onBack;

  @override
  State<SettingsPageLabHost> createState() => _Md3eSettingsPageLabHostState();
}

class _Md3eSettingsPageLabHostState extends State<SettingsPageLabHost> {
  late SettingsLabState _labState = widget.initialLabState;

  void _onLabStateChanged(SettingsLabState next) {
    setState(() => _labState = next);
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        ...labSettingsProviderOverrides(),
        // The lab root supplies an isolated in-memory preference owner.
        // ignore: riverpod_lint/scoped_providers_should_specify_dependencies
        ageBrowsingPreferencesProvider.overrideWith(_LabAgePreferences.new),
      ],
      child: SettingsLayout(
        initialCategory: widget.initialCategory,
        labState: _labState,
        onLabStateChanged: _onLabStateChanged,
        onBack: widget.onBack,
        sectionsBuilder: (BuildContext context, SettingsCategory category) {
          if (category == SettingsCategory.libraryBrowse) {
            return [
              SettingsSection(tiles: libraryBrowseHealthyModeTiles(context)),
            ];
          }
          return labSettingsSectionsFor(
            context,
            category,
            labState: _labState,
            onLabStateChanged: _onLabStateChanged,
          );
        },
      ),
    );
  }
}

class _LabAgePreferences extends AgeBrowsingPreferencesNotifier {
  @override
  Future<AgeBrowsingPreferences> build() async =>
      AgeBrowsingPreferences.defaults;

  @override
  Future<void> setHealthyMode(bool value) async {
    state = AsyncData(AgeBrowsingPreferences(healthyMode: value));
  }
}
