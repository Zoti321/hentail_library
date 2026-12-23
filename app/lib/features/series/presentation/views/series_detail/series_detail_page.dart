import 'dart:async';

import 'package:hentai_library/features/comic/public/providers/comic_detail_providers.dart';
import 'package:hentai_library/features/series/application/reorder_series_page_items_use_case.dart';

import 'package:hentai_library/shared/presentation/providers/comic_return_series_providers.dart';
import 'package:flutter/material.dart';
import 'package:hentai_library/shared/domain/models/value_objects/author_ref.dart';
import 'package:hentai_library/shared/application/errors/app_exception.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/presentation/providers/file_explorer_providers.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/series/presentation/providers/series_by_id_provider.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_comics_catalog_controller.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_comics_catalog_state.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_page_size_notifier.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_page_size_providers.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_cover.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_entry.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_layout.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/features/series/domain/series_comic_page_item.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_comics_metadata.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/features/series/presentation/actions/series_metadata_edit_presenters.dart';
import 'package:hentai_library/shared/presentation/providers/author_detail_providers.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/shared/ui/catalog/detail/detail_back_header.dart';
import 'package:hentai_library/shared/ui/catalog/detail/detail_status_scaffold.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_reorder_mode_notifier.dart';

export 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_layout.dart';
export 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_view_object.dart';

/// 生产系列详情页（MD3E）：服务端分页的漫画网格经映射层渲染 [SeriesDetailLayout]。
class SeriesDetailPage extends ConsumerWidget {
  const SeriesDetailPage({super.key, required this.seriesId});

  final String seriesId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Series?> seriesAsync = ref.watch(
      seriesByIdProvider(seriesId),
    );

    return M3ETheme(
      data: withAppFontFamily(M3ETheme.of(context)),
      child: ColoredBox(
        color: M3ETheme.of(context).colorScheme.surface,
        child: seriesAsync.when(
          data: (Series? series) {
            if (series == null) {
              final AppLocalizations l10n = context.l10n;
              final String id = seriesId.trim();
              return DetailNotFoundStatus(
                icon: LucideIcons.library,
                label: l10n.seriesDetailNotFound(
                  id.isNotEmpty ? id : l10n.seriesDetailUnknown,
                ),
              );
            }
            return _SeriesDetailContent(
              key: ValueKey(series.id),
              series: series,
            );
          },
          loading: () => const DetailLoadingStatus(),
          error: (Object error, StackTrace _) => DetailErrorStatus(
            label: context.l10n.seriesDetailLoadFailed(error.toString()),
          ),
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
        ),
      ),
    );
  }
}

class _SeriesDetailContent extends ConsumerStatefulWidget {
  const _SeriesDetailContent({super.key, required this.series});

  final Series series;

  @override
  ConsumerState<_SeriesDetailContent> createState() =>
      _SeriesDetailContentState();
}

class _SeriesDetailContentState extends ConsumerState<_SeriesDetailContent> {
  late VoidCallback _clearModes;

  @override
  void dispose() {
    _clearModes();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.read(seriesReorderModeProvider.notifier);
    final selection = ref.read(catalogSelectionProvider.notifier);
    final id = widget.series.id;
    _clearModes = () {
      mode.exitAfterLeaving(id);
      selection.exitAfterLeavingSeries();
    };
    return _SeriesDetailLoaded(series: widget.series);
  }
}

/// 订阅系列元数据；目录分页下沉到 [_SeriesDetailCatalogLayout]。
class _SeriesDetailLoaded extends ConsumerWidget {
  const _SeriesDetailLoaded({required this.series});

  final Series series;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SeriesComicsMetadata? metadata = ref
        .watch(seriesComicsMetadataProvider(series.id))
        .value;
    return _SeriesDetailCatalogLayout(series: series, metadata: metadata);
  }
}

/// 只订阅目录与页大小，组装 [SeriesDetailLayout]。
class _SeriesDetailCatalogLayout extends ConsumerWidget {
  const _SeriesDetailCatalogLayout({
    required this.series,
    required this.metadata,
  });

  final Series series;
  final SeriesComicsMetadata? metadata;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String seriesId = series.id;
    final provider = seriesDetailComicsCatalogControllerProvider(seriesId);
    final query = ref.watch(provider);
    final catalog = query.value;
    final int pageSize =
        catalog?.pageSize ?? ref.watch(seriesDetailActivePageSizeProvider);
    final int page = catalog?.pagination.page ?? 1;
    final int totalPages = catalog?.pagination.totalPages ?? 1;
    final List<SeriesComicPageItem> items =
        catalog?.items ?? const <SeriesComicPageItem>[];

    final SeriesDetailViewObject entry = seriesDetailEntry(
      series: series,
      cover: SeriesDetailCover(seriesId: seriesId),
      metadata: metadata,
      pageItems: items,
      page: page,
      pageSize: pageSize,
      readPages: ref.watch(comicReadPageIndexByIdProvider).value ?? const {},
    );
    final AppLocalizations l10n = context.l10n;
    final bool complete =
        catalog != null &&
        items.length ==
            (catalog.pagination.totalCount - (page - 1) * pageSize).clamp(
              0,
              pageSize,
            );
    Future<void> reorder(int from, int to) async {
      if (catalog == null) return;
      final result = await ref
          .read(provider.notifier)
          .reorder(catalog, from, to);
      if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final current = ref.read(provider).value;
      if (current?.pageSize != pageSize || current?.pagination.page != page) {
        return;
      }
      final String? message = switch (result) {
        SeriesReorderResult.changed => l10n.seriesReorderSaved(
          to > from ? to : to + 1,
        ),
        SeriesReorderResult.conflict => l10n.seriesReorderConflict,
        SeriesReorderResult.failed => l10n.seriesReorderPersistFailed,
        SeriesReorderResult.unchanged => null,
      };
      if (message != null) showAppSnackbar(context, message: message);
    }

    void openComic(String id) {
      ref.read(rememberComicReturnSeriesCommandProvider)(seriesId);
      ref.read(appNavigatorProvider).pushComicDetail(id);
    }

    return SeriesDetailLayout(
      loading: query.isLoading,
      saving: catalog?.saving ?? false,
      error: switch (catalog?.failure) {
        SeriesPageFailure.afterCommit => l10n.seriesReorderRefreshFailed,
        SeriesPageFailure.load => l10n.seriesReorderLoadFailed,
        null => query.hasError ? l10n.seriesReorderLoadFailed : null,
      },
      onRetry: () => ref.read(provider.notifier).reloadKeepingPage(),
      onReorder: complete ? reorder : null,
      seriesId: seriesId,
      entry: entry,
      page: page,
      pageSize: pageSize,
      totalPages: totalPages,
      onPageChanged: (int target) => ref
          .read(seriesDetailComicsCatalogControllerProvider(seriesId).notifier)
          .setPage(target),
      onPageSizeChanged: (int size) =>
          ref.read(seriesDetailPageSizeProvider.notifier).setPageSize(size),
      onBack: () => DetailBackHeader.popOrGoLibrary(context),
      onEdit: () => showSeriesMetadataEdit(context: context, series: series),
      moreMenuEntries: <M3EMenuNode>[
        M3EMenuEntry(
          label: l10n.refreshMetadata,
          leading: const Icon(LucideIcons.refreshCw),
          onPressed: () => _refreshMetadata(context, ref, series),
        ),
        M3EMenuEntry(
          label: l10n.catalogSelectionEnter,
          leading: const Icon(LucideIcons.squareCheck),
          onPressed: () => ref
              .read(catalogSelectionProvider.notifier)
              .enter(CatalogSelectionHost.seriesDetail),
        ),
        M3EMenuEntry(
          label: l10n.comicDetailShowInExplorer,
          leading: const Icon(LucideIcons.folderOpen),
          onPressed: () => _showInExplorer(context, ref, series),
        ),
      ],
      onAuthorTap: (AuthorRef author) => author.hasIdentity
          ? ref.read(openAuthorByIdCommandProvider)(context, author.id!)
          : ref.read(openAuthorByNameCommandProvider)(context, author.name),
      onOpenComic: openComic,
    );
  }
}

Future<void> _refreshMetadata(
  BuildContext context,
  WidgetRef ref,
  Series series,
) async {
  try {
    final MetadataRefreshBatchResult result = await ref.read(
      refreshSeriesMetadataCommandProvider,
    )(seriesId: series.id, name: series.name);
    if (!context.mounted) {
      return;
    }
    showMetadataRefreshBatchToast(context, result);
  } catch (err) {
    if (context.mounted) {
      showErrorSnackbar(context, err);
    }
  }
}

void _showInExplorer(BuildContext context, WidgetRef ref, Series series) {
  final AppLocalizations l10n = context.l10n;
  unawaited(
    ref.read(showInFileExplorerProvider)(series.folderPath).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      if (!context.mounted) {
        return;
      }
      if (error is AppException) {
        showErrorSnackbar(context, error);
        return;
      }
      showErrorSnackbar(
        context,
        AppException(
          l10n.comicDetailShowInExplorerFailed,
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    }),
  );
}
