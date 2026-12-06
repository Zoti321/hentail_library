import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_trash_counts.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_media_summary_providers.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Media overview Image set trash count entry (ADR-0070/0072); no purge ownership.
class ImageSetTrashMediaSummary extends ConsumerWidget {
  const ImageSetTrashMediaSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final summary = ref.watch(imageSetTrashMediaSummaryProvider);
    return SettingsSection(
      margin: EdgeInsets.zero,
      title: Text(l10n.mediaImageSetTrashSection),
      tiles: <Widget>[
        summary.when(
          skipLoadingOnReload: true,
          // Observation-only: refresh in place (SettingsActionTile — no nav chevron).
          data: (TrashedImageSetCounts counts) => SettingsActionTile(
            leading: Symbols.delete_sweep,
            title: Text(l10n.mediaImageSetTrashTitle),
            description: Text(l10n.mediaImageSetTrashCaption),
            value: Text(
              NumberFormat.decimalPattern(
                Localizations.localeOf(context).toLanguageTag(),
              ).format(counts.total),
            ),
            trailing: Tooltip(
              message: l10n.commonRefresh,
              child: const Icon(Symbols.refresh, size: 20),
            ),
            onTap: () => ref.invalidate(imageSetTrashMediaSummaryProvider),
          ),
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: M3EProgressIndicator.linear(),
          ),
          error: (Object error, StackTrace stack) => SettingsActionTile(
            leading: Symbols.delete_sweep,
            title: Text(l10n.mediaImageSetTrashTitle),
            description: Text(l10n.shellLoadFailed),
            trailing: Tooltip(
              message: l10n.commonRetry,
              child: const Icon(Symbols.refresh, size: 20),
            ),
            onTap: () => ref.invalidate(imageSetTrashMediaSummaryProvider),
          ),
        ),
      ],
    );
  }
}
