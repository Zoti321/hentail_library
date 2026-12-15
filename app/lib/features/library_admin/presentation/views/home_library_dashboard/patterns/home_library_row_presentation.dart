import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_state.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_scan_progress_presentation.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';

import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 首页库列表行共用的展示映射（静态行与可拖拽行共用，避免两处各写一份）。
IconData homeLibraryKindIcon(HomeLibraryKind kind) {
  return switch (kind) {
    HomeLibraryKind.local => Symbols.folder,
    HomeLibraryKind.remote => Symbols.cloud,
  };
}

Color homeLibraryHintColor(M3EColorScheme scheme, HomeLibraryRowHint hint) {
  return switch (hint) {
    HomeLibraryRowHint.unreachable => scheme.error,
    HomeLibraryRowHint.syncWarning => scheme.tertiary,
    HomeLibraryRowHint.none => scheme.onSurfaceVariant,
  };
}

IconData homeLibraryRowIcon(HomeLibraryDashboardRow row) {
  if (row.catalogKind == HomeLibraryCatalogKind.imageSet) {
    return Symbols.photo_library;
  }
  return homeLibraryKindIcon(row.kind);
}

String homeLibraryStatsLine(
  AppLocalizations l10n,
  HomeLibraryDashboardRow row,
) {
  if (row.catalogKind == HomeLibraryCatalogKind.imageSet) {
    return l10n.imageSetLibraryKindLabel;
  }
  return '${l10n.comicCount(row.comicCount)} · ${l10n.librarySeriesCount(row.seriesCount)}';
}

String? homeLibrarySyncLine(BuildContext context, DateTime? at) {
  if (at == null) {
    return null;
  }
  final AppLocalizations l10n = AppLocalizations.of(context);
  final String locale = Localizations.localeOf(context).toString();
  final String formatted = DateFormat.yMd(locale).add_Hm().format(at);
  return '${l10n.homeLibraryLastSyncLabel} · $formatted';
}

String? homeLibraryStatusLine(
  AppLocalizations l10n,
  HomeLibraryDashboardRow row, {
  LibrarySyncState? sync,
}) {
  if (row.scanInProgress) {
    final SyncLibraryProgress? progress =
        sync?.activity.activeLibraryId == row.libraryId ? sync?.progress : null;
    final String phase = homeLibraryScanStatusLabel(l10n, progress: progress);
    final String? count = progress == null
        ? null
        : libraryScanProgressCountLine(l10n, progress);
    return count == null ? phase : '$phase · $count';
  }
  if (row.syncStatus == HomeLibrarySyncStatus.queued) {
    return l10n.librarySyncQueued;
  }
  if (row.metadataRefreshInProgress) {
    return l10n.homeLibraryMetadataRefreshInProgressHint;
  }
  return switch (row.hint) {
    HomeLibraryRowHint.syncWarning =>
      row.staleDays == null
          ? l10n.homeLibrarySyncRecommendedHint
          : l10n.homeLibrarySyncWarningHint(row.staleDays!),
    HomeLibraryRowHint.unreachable => l10n.homeLibraryUnreachableHint,
    HomeLibraryRowHint.none => null,
  };
}
