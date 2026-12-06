import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/age_browsing_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/l10n/library_display_target_l10n.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Settings «Interface» tiles owned by `library_browse` (ADR-0081).
List<Widget> libraryBrowseInterfaceSettingsSections(BuildContext context) {
  return const <Widget>[
    SettingsSection(tiles: <Widget>[_DefaultLibraryDisplayTargetTile()]),
  ];
}

/// Prefer-root Series tile for Settings «Library browse» (ADR-0081).
List<Widget> libraryBrowsePreferRootSeriesTiles(BuildContext context) {
  return const <Widget>[_PreferLibraryRootSeriesTile()];
}

/// Healthy mode tile for Settings «Library browse» (ADR-0082).
List<Widget> libraryBrowseHealthyModeTiles(BuildContext context) {
  return const <Widget>[_HealthyModeTile()];
}

class _DefaultLibraryDisplayTargetTile extends ConsumerWidget {
  const _DefaultLibraryDisplayTargetTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final LibraryDisplayTarget preference = ref.watch(
      libraryBrowseShellPreferencesProvider.select(
        (AsyncValue<LibraryBrowseShellPreferences> async) =>
            async.asData?.value.defaultLibraryDisplayTarget ??
            LibraryBrowseShellPreferences.defaultDisplayTarget,
      ),
    );
    return SettingsNavigationTile(
      leading: Symbols.tab,
      title: Text(l10n.settingsDefaultLibraryDisplayTargetLabel),
      description: Text(l10n.settingsDefaultLibraryDisplayTargetDescription),
      value: Text(l10n.libraryDisplayTargetTabLabel(preference)),
      onTap: () => pickAnchoredOption<LibraryDisplayTarget>(
        context,
        options: LibraryDisplayTarget.values,
        selected: preference,
        labelOf: l10n.libraryDisplayTargetTabLabel,
        onSelected: (LibraryDisplayTarget value) => ref
            .read(libraryBrowseShellPreferencesProvider.notifier)
            .setDefaultLibraryDisplayTarget(value),
      ),
    );
  }
}

class _PreferLibraryRootSeriesTile extends ConsumerWidget {
  const _PreferLibraryRootSeriesTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      libraryBrowseShellPreferencesProvider.select(
        (AsyncValue<LibraryBrowseShellPreferences> async) =>
            async.asData?.value.preferLibraryRootSeries ??
            LibraryBrowseShellPreferences.defaultPreferLibraryRootSeries,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.low_priority,
      title: Text(l10n.settingsPreferLibraryRootSeriesLabel),
      description: Text(l10n.settingsPreferLibraryRootSeriesDescription),
      value: enabled,
      onChanged: (bool value) => ref
          .read(libraryBrowseShellPreferencesProvider.notifier)
          .setPreferLibraryRootSeries(value),
    );
  }
}

class _HealthyModeTile extends ConsumerWidget {
  const _HealthyModeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      ageBrowsingPreferencesProvider.select(
        (AsyncValue<AgeBrowsingPreferences> async) =>
            async.asData?.value.healthyMode ??
            AgeBrowsingPreferences.defaultHealthyMode,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.shield,
      title: Text(l10n.settingsHealthyModeLabel),
      description: Text(l10n.settingsHealthyModeDescription),
      value: enabled,
      onChanged: (bool value) => ref
          .read(ageBrowsingPreferencesProvider.notifier)
          .setHealthyMode(value),
    );
  }
}
