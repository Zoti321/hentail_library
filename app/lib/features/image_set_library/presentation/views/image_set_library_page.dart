import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/image_set_library/domain/image_set.dart';
import 'package:eromi/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_card.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_ingest_sheet.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_cover.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_library_filter_sheet.dart';
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/features/library_admin/public/ui/l10n/library_admin_l10n.dart';
import 'package:eromi/features/library_browse/public.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/application/errors/error_message.dart';
import 'package:eromi/shared/domain/models/value_objects/page_request.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Image set 库浏览：header + paged body；会话内 card/list；同步 busy 投影。
class ImageSetLibraryPage extends ConsumerStatefulWidget {
  const ImageSetLibraryPage({
    super.key,
    required this.libraryId,
    required this.displayName,
    this.initialViewMode = CatalogViewMode.grid,
  });

  final String libraryId;
  final String displayName;

  /// Lab / tests may start in list; production browse defaults to grid.
  final CatalogViewMode initialViewMode;

  @override
  ConsumerState<ImageSetLibraryPage> createState() =>
      _ImageSetLibraryPageState();
}

class _ImageSetLibraryPageState extends ConsumerState<ImageSetLibraryPage> {
  final ScrollController _listScrollController = ScrollController();
  late CatalogViewMode _viewMode = widget.initialViewMode;

  void _showIngestDialog(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    unawaited(
      LabDialogPresenter.showBasic<void>(
        context,
        dialog: Builder(
          builder: (BuildContext dialogContext) => M3EDialog(
            title: l10n.ingestTitle,
            content: SizedBox(
              width: 480,
              child: ImageSetIngestSheet(libraryId: widget.libraryId),
            ),
            actions: <Widget>[
              M3EButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: M3EButtonStyle.text,
                label: Text(l10n.commonCancel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _setCatalogPageIndex(int page) {
    ref
        .read(imageSetCatalogPageIndexProvider.notifier)
        .setPage(widget.libraryId, page);
  }

  @override
  void dispose() {
    _listScrollController.dispose();
    super.dispose();
  }

  void _openDetail(ImageSetCatalogItem item) {
    ref
        .read(appNavigatorProvider)
        .pushImageSetDetail(widget.libraryId, item.imageSet.imageSetId);
  }

  void _setViewMode(CatalogViewMode mode) {
    setState(() => _viewMode = mode);
  }

  Future<void> _setPageSize(int pageSize) async {
    final libraryId = widget.libraryId;
    final ImageSetBrowsePreferences? current = ref
        .read(imageSetBrowsePreferencesProvider(libraryId))
        .asData
        ?.value;
    if (current == null) {
      return;
    }
    final ImageSetBrowsePreferencesNotifier prefs = ref.read(
      imageSetBrowsePreferencesProvider(libraryId).notifier,
    );
    final ImageSetCatalogPageIndexNotifier pageIndex = ref.read(
      imageSetCatalogPageIndexProvider.notifier,
    );
    await prefs.replace(current.copyWith(pageSize: pageSize));
    if (!mounted) {
      return;
    }
    pageIndex.setPage(libraryId, 1);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final double horizontalInset = PageLayoutSpec.of(context).horizontalInset;
    final LibrarySyncState syncState = ref.watch(librarySyncStateProvider);
    final LibrarySyncRowStatus status = syncState.activity.statusFor(
      widget.libraryId,
    );
    final AsyncValue<ImageSetBrowsePreferences> prefsAsync = ref.watch(
      imageSetBrowsePreferencesProvider(widget.libraryId),
    );
    final AsyncValue<PagedImageSetCatalog> catalogAsync = ref.watch(
      imageSetCatalogPageProvider(widget.libraryId),
    );
    final bool filterActive =
        prefsAsync.asData?.value.hasActiveFilters ?? false;
    final int pageSize = prefsAsync.asData?.value.pageSize ?? kDefaultPageSize;

    // Opaque canvas (same as LibraryPage): transparent Material + FadeThrough
    // makes the shell leading-radius cusp flash during image-set entry.
    return Material(
      color: labBrowseCanvasColor(theme.colorScheme),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: theme.spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalInset),
              child: LibraryPageHeader(
                title: widget.displayName,
                filterSortActive: filterActive,
                pageSize: pageSize,
                onPageSizeChanged: _setPageSize,
                onFilterSort: () => ImageSetLibraryFilterSheet.show(
                  context,
                  libraryId: widget.libraryId,
                ),
                overflowMenuEntries: <M3EMenuNode>[
                  if (status == LibrarySyncRowStatus.syncing)
                    M3EMenuEntry(
                      label: syncState.targetLibraryId == null
                          ? l10n.libraryCancelSyncRun
                          : l10n.libraryCancelScan,
                      leading: const Icon(Icons.close),
                      onPressed: () =>
                          ref.read(cancelLibraryScanCommandProvider)(),
                    ),
                  M3EMenuEntry(
                    label: context.l10n.ingestTitle,
                    leading: const Icon(Icons.archive_outlined),
                    onPressed: () => _showIngestDialog(context),
                  ),
                ],
              ),
            ),
            if (status == LibrarySyncRowStatus.queued)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontalInset),
                child: Text(
                  l10n.librarySyncQueued,
                  style: theme.typeScale.bodySmall,
                ),
              ),
            if (status == LibrarySyncRowStatus.syncing) ...<Widget>[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontalInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(height: theme.spacing.sm),
                    const LinearProgressIndicator(
                      key: ValueKey<String>('imageSetSyncProgress'),
                    ),
                    SizedBox(height: theme.spacing.xs),
                    Text(
                      syncState.progress != null
                          ? l10n.scanDialogRunningPhaseLabel(
                              syncState.progress!,
                            )
                          : l10n.imageSetLibrarySyncing,
                      style: theme.typeScale.bodySmall.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(height: theme.spacing.md),
            Expanded(
              child: catalogAsync.when(
                data: (PagedImageSetCatalog catalog) => _CatalogBody(
                  chipGrouped: prefsAsync.value?.chips.groupCatalogId != null,
                  libraryId: widget.libraryId,
                  catalog: catalog,
                  viewMode: _viewMode,
                  onViewModeChanged: _setViewMode,
                  scrollController: _listScrollController,
                  horizontalInset: horizontalInset,
                  onOpen: _openDetail,
                  onPageChanged: _setCatalogPageIndex,
                ),
                loading: () => _ScrollableBodyChrome(
                  viewMode: _viewMode,
                  onViewModeChanged: _setViewMode,
                  horizontalInset: horizontalInset,
                  scrollController: _listScrollController,
                  slivers: const <Widget>[
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                ),
                error: (Object error, StackTrace _) => _ScrollableBodyChrome(
                  viewMode: _viewMode,
                  onViewModeChanged: _setViewMode,
                  horizontalInset: horizontalInset,
                  scrollController: _listScrollController,
                  slivers: <Widget>[
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _MessageText(
                        l10n.imageSetListLoadFailed(appErrorMessage(error)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogBody extends StatelessWidget {
  const _CatalogBody({
    required this.chipGrouped,
    required this.libraryId,
    required this.catalog,
    required this.viewMode,
    required this.onViewModeChanged,
    required this.scrollController,
    required this.horizontalInset,
    required this.onOpen,
    required this.onPageChanged,
  });

  final String libraryId;
  final PagedImageSetCatalog catalog;
  final bool chipGrouped;
  final CatalogViewMode viewMode;
  final ValueChanged<CatalogViewMode> onViewModeChanged;
  final ScrollController scrollController;
  final double horizontalInset;
  final ValueChanged<ImageSetCatalogItem> onOpen;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final List<ImageSetCatalogItem> items = catalog.items;
    final List<Widget> contentSlivers = <Widget>[
      if (items.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: _MessageText(l10n.imageSetListEmpty),
        )
      else if (viewMode == CatalogViewMode.list)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: horizontalInset),
          sliver: SliverList.builder(
            itemCount: items.length,
            itemBuilder: (BuildContext context, int index) {
              final ImageSetCatalogItem item = items[index];
              final ImageSet set = item.imageSet;
              final bool showGroupHeader =
                  index == 0 ||
                  items[index - 1].groupChipName != item.groupChipName ||
                  items[index - 1].groupAuthorName != item.groupAuthorName;
              final bool groupingActive =
                  chipGrouped ||
                  items.any(
                    (ImageSetCatalogItem e) => e.groupAuthorName != null,
                  );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (groupingActive && showGroupHeader)
                    Padding(
                      padding: EdgeInsets.only(
                        top: theme.spacing.sm,
                        bottom: theme.spacing.xs,
                      ),
                      child: Text(
                        chipGrouped
                            ? item.groupChipName ?? l10n.chipFilterUnassigned
                            : item.groupAuthorName == null
                            ? l10n.imageSetGroupUnassignedAuthor
                            : l10n.imageSetGroupAuthorLabel(
                                item.groupAuthorName!,
                              ),
                        style: theme.typeScale.titleSmall,
                      ),
                    ),
                  ListTile(
                    key: ValueKey<String>('imageSet-${set.imageSetId}'),
                    leading: SizedBox(
                      width: 48,
                      height: 48,
                      child: ImageSetCover(
                        libraryId: libraryId,
                        imageSetId: set.imageSetId,
                      ),
                    ),
                    title: Text(
                      set.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      l10n.imageSetDetailImageCount(item.imageCount),
                    ),
                    onTap: () => onOpen(item),
                  ),
                ],
              );
            },
          ),
        )
      else
        CatalogGridSliver(
          itemCount: items.length,
          hasSubtitle: true,
          itemBuilder: (BuildContext context, int index, CatalogGridLayout _) {
            final ImageSetCatalogItem item = items[index];
            final ImageSet set = item.imageSet;
            return ImageSetCard(
              key: chipGrouped
                  ? ValueKey((set.imageSetId, item.groupChipName))
                  : ValueKey<String>('imageSet-${set.imageSetId}'),
              libraryId: libraryId,
              imageSetId: set.imageSetId,
              title: chipGrouped
                  ? '${item.groupChipName ?? l10n.chipFilterUnassigned} · ${set.name}'
                  : set.name,
              imageCount: item.imageCount,
              onTap: () => onOpen(item),
            );
          },
        ),
      if (items.isNotEmpty && catalog.totalPages > 1)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontalInset,
            theme.spacing.md,
            horizontalInset,
            theme.spacing.lg,
          ),
          sliver: SliverToBoxAdapter(
            child: Pagination(
              page: catalog.page,
              totalPages: catalog.totalPages,
              totalItems: catalog.totalCount,
              onPageChanged: onPageChanged,
            ),
          ),
        ),
    ];

    return _ScrollableBodyChrome(
      viewMode: viewMode,
      onViewModeChanged: onViewModeChanged,
      horizontalInset: horizontalInset,
      scrollController: scrollController,
      slivers: contentSlivers,
    );
  }
}

/// Body-top view-mode controls that scroll away with the catalog.
class _ScrollableBodyChrome extends StatelessWidget {
  const _ScrollableBodyChrome({
    required this.viewMode,
    required this.onViewModeChanged,
    required this.horizontalInset,
    required this.scrollController,
    required this.slivers,
  });

  final CatalogViewMode viewMode;
  final ValueChanged<CatalogViewMode> onViewModeChanged;
  final double horizontalInset;
  final ScrollController scrollController;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    return Scrollbar(
      controller: scrollController,
      thumbVisibility: true,
      child: CustomScrollView(
        controller: scrollController,
        slivers: <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalInset,
              0,
              horizontalInset,
              theme.spacing.sm,
            ),
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerRight,
                child: CatalogViewModeButtonGroup(
                  mode: viewMode,
                  onModeChanged: onViewModeChanged,
                ),
              ),
            ),
          ),
          ...slivers,
        ],
      ),
    );
  }
}

class _MessageText extends StatelessWidget {
  const _MessageText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.typeScale.bodyMedium.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
