import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_trash/domain/trashed_comic.dart';
import 'package:hentai_library/features/comic_trash/presentation/providers/comic_trash_providers.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Media overview 的 Comic trash 摘要与回收站入口（ADR-0070）；不含 purge。
class ComicTrashMediaSummary extends ConsumerWidget {
  const ComicTrashMediaSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final summary = ref.watch(comicTrashMediaSummaryProvider);
    return SettingsSection(
      margin: EdgeInsets.zero,
      title: Text(l10n.navTrash),
      tiles: <Widget>[
        summary.when(
          skipLoadingOnReload: true,
          data: (TrashedComicCounts counts) => SettingsNavigationTile(
            leading: Symbols.delete_outline,
            title: Text(l10n.navTrash),
            description: Text(l10n.homeTrashCardCaption),
            value: Text(
              NumberFormat.decimalPattern(
                Localizations.localeOf(context).toLanguageTag(),
              ).format(counts.total),
            ),
            onTap: () => ref.read(appNavigatorProvider).pushTrash(),
          ),
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: M3EProgressIndicator.linear(),
          ),
          // Error path retries in place — do not imply navigation.
          error: (Object error, StackTrace stack) => SettingsActionTile(
            leading: Symbols.delete_outline,
            title: Text(l10n.navTrash),
            description: Text(l10n.shellLoadFailed),
            trailing: Tooltip(
              message: l10n.commonRetry,
              child: const Icon(Symbols.refresh, size: 20),
            ),
            onTap: () => ref.invalidate(comicTrashMediaSummaryProvider),
          ),
        ),
      ],
    );
  }
}
