import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/reading_history/presentation/models/history_card_item.dart';
import 'package:hentai_library/features/reading_history/presentation/widgets/history_list_progress.dart';
import 'package:hentai_library/features/reading_history/presentation/widgets/reading_history_list_item.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/presentation/providers/comic_return_series_providers.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 生产 `/history` 列表行：打开阅读器 + 删除记录。
class HistoryListItem extends ConsumerWidget {
  const HistoryListItem({
    super.key,
    required this.item,
    required this.onDeleteRecord,
    this.gridIndex,
    this.coverViewportScope,
    this.deferCoverLoad = false,
  });

  final HistoryCardItem item;
  final VoidCallback onDeleteRecord;
  final int? gridIndex;
  final String? coverViewportScope;

  /// 首帧前不挂 [ComicCoverContent]，避免与列表建树同帧争用 FRB。
  final bool deferCoverLoad;

  void _openComicDetail(WidgetRef ref) {
    ref.read(clearComicReturnSeriesCommandProvider)();
    ref.read(appNavigatorProvider).pushComicDetail(item.comicId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final int currentPage = historyListCurrentPage(item.pageIndex);
    final int totalPages = historyListTotalPages(
      pageCount: item.pageCount,
      currentPage: currentPage,
    );
    void openReader() {
      ref.read(appNavigatorProvider).openReader(comicId: item.comicId);
    }

    final Widget cover = deferCoverLoad
        ? const ComicCoverPlaceholder(
            variant: ComicCoverPlaceholderVariant.card,
            kind: ComicCoverPlaceholderKind.loading,
          )
        : ComicCoverContent(
            comicId: item.comicId,
            gridIndex: gridIndex,
            coverViewportScope: coverViewportScope,
          );

    return ReadingHistoryListItem(
      title: item.title,
      cover: cover,
      currentPage: currentPage,
      totalPages: totalPages,
      lastReadTime: item.lastReadTime,
      onTap: openReader,
      onContinueReading: openReader,
      moreMenuEntries: <ReadingHistoryMoreMenuEntry>[
        ReadingHistoryMoreMenuEntry(
          label: l10n.historyGoToComicDetail,
          leading: const Icon(LucideIcons.bookOpen),
          onSelected: () => _openComicDetail(ref),
        ),
        ReadingHistoryMoreMenuEntry(
          label: l10n.historyDeleteRecord,
          leading: Icon(LucideIcons.trash2, color: scheme.error),
          isDestructive: true,
          onSelected: onDeleteRecord,
        ),
      ],
    );
  }
}
