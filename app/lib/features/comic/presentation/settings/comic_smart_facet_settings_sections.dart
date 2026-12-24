import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:eromi/features/comic/presentation/view_models/comic_smart_facet_preferences_notifier.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Smart facet match tile for Settings «Library browse» (ADR-0082).
List<Widget> comicSmartFacetSettingsTiles(BuildContext context) {
  return const <Widget>[_SmartFacetMatchTile()];
}

class _SmartFacetMatchTile extends ConsumerWidget {
  const _SmartFacetMatchTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      comicSmartFacetPreferencesProvider.select(
        (AsyncValue<ComicSmartFacetPreferences> async) =>
            async.asData?.value.enabled ??
            ComicSmartFacetPreferences.defaultEnabled,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.auto_awesome,
      title: Text(l10n.smartFacetMatchToggleLabel),
      value: enabled,
      onChanged: (bool value) => ref
          .read(comicSmartFacetPreferencesProvider.notifier)
          .setEnabled(value),
    );
  }
}
