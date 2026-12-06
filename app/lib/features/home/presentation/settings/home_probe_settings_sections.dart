import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_preferences_notifier.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Library resource probe hints tile for Settings «Library browse» (ADR-0082).
List<Widget> homeProbeHintsSettingsTiles(BuildContext context) {
  return const <Widget>[_LibraryResourceProbeHintsTile()];
}

class _LibraryResourceProbeHintsTile extends ConsumerWidget {
  const _LibraryResourceProbeHintsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      homeProbePreferencesProvider.select(
        (AsyncValue<HomeProbePreferences> async) =>
            async.asData?.value.hintsEnabled ??
            HomeProbePreferences.defaultHintsEnabled,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.manage_search,
      title: Text(l10n.settingsLibraryResourceProbeHintsLabel),
      description: Text(l10n.settingsLibraryResourceProbeHintsDescription),
      value: enabled,
      onChanged: (bool value) => ref
          .read(homeProbePreferencesProvider.notifier)
          .setHintsEnabled(value),
    );
  }
}
