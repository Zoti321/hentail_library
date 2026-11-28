import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/unclassified_resources.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_media_summary_providers.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Media overview Unclassified resource rollup (ADR-0070/0071); no management UI.
class UnclassifiedMediaSummary extends ConsumerWidget {
  const UnclassifiedMediaSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final summary = ref.watch(unclassifiedMediaSummaryProvider);
    return SettingsSection(
      margin: EdgeInsets.zero,
      title: Text(l10n.mediaUnclassifiedSection),
      tiles: <Widget>[
        summary.when(
          skipLoadingOnReload: true,
          data: (UnclassifiedResourcesMediaTotals totals) {
            if (totals.libraryCount == 0) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l10n.mediaUnclassifiedNoImageSetLibraries),
              );
            }
            final NumberFormat format = NumberFormat.decimalPattern(
              Localizations.localeOf(context).toLanguageTag(),
            );
            // Observation-only: refresh in place (SettingsActionTile — no nav chevron).
            return SettingsActionTile(
              leading: Symbols.folder_off,
              title: Text(l10n.mediaUnclassifiedTitle),
              description: Text(
                l10n.mediaUnclassifiedCaption(
                  format.format(totals.rootCount),
                  format.format(totals.underSetCount),
                ),
              ),
              value: Text(format.format(totals.total)),
              trailing: Tooltip(
                message: l10n.commonRefresh,
                child: const Icon(Symbols.refresh, size: 20),
              ),
              onTap: () => ref.invalidate(unclassifiedMediaSummaryProvider),
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: M3EProgressIndicator.linear(),
          ),
          error: (Object error, StackTrace stack) => SettingsActionTile(
            leading: Symbols.folder_off,
            title: Text(l10n.mediaUnclassifiedTitle),
            description: Text(l10n.shellLoadFailed),
            trailing: Tooltip(
              message: l10n.commonRetry,
              child: const Icon(Symbols.refresh, size: 20),
            ),
            onTap: () => ref.invalidate(unclassifiedMediaSummaryProvider),
          ),
        ),
      ],
    );
  }
}
