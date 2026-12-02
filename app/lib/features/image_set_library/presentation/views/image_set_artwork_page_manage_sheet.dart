import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_page_grid.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Result of page manage sheet: [sourceEmptied] when all pages moved away.
class ArtworkPageManageResult {
  const ArtworkPageManageResult({this.sourceEmptied = false});

  final bool sourceEmptied;
}

/// Opens Artwork page manage: bottom sheet (< expanded) or detached side sheet.
Future<ArtworkPageManageResult?> showImageSetArtworkPageManage({
  required BuildContext context,
  required String libraryId,
  required String imageSetId,
  required ImageSetArtwork artwork,
  required Map<String, ImageSetImage> imageById,
}) {
  final double viewportWidth = MediaQuery.sizeOf(context).width;
  final OverlayRouteScopeSnapshot scope = OverlayRouteScopeSnapshot.capture(
    context,
  );
  final M3EThemeData m3e = withAppFontFamily(M3ETheme.of(context));
  final String title = context.l10n.artworkManagePagesTitle;
  final Widget body = OverlayRouteScope(
    scope: scope,
    child: M3ETheme(
      data: m3e,
      child: ImageSetArtworkPageManageBody(
        libraryId: libraryId,
        imageSetId: imageSetId,
        artwork: artwork,
        imageById: imageById,
      ),
    ),
  );

  if (viewportWidth < Breakpoints.expanded) {
    return M3EBottomSheet.show<ArtworkPageManageResult>(
      context,
      initialValue: M3EBottomSheetValue.collapsed,
      theme: m3e.bottomSheetTheme,
      builder: (BuildContext sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(
                  m3e.spacing.lg,
                  m3e.spacing.sm,
                  m3e.spacing.lg,
                  m3e.spacing.sm,
                ),
                child: Text(
                  title,
                  style: m3e.typeScale.titleMedium.copyWith(
                    color: m3e.colorScheme.onSurface,
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  return M3ESideSheet.show<ArtworkPageManageResult>(
    context,
    title: title,
    width: libraryFilterSortSideSheetWidthForViewport(viewportWidth),
    detached: true,
    theme: libraryFilterSortSideSheetTheme(m3e),
    scrollable: false,
    body: body,
  );
}

/// Page manage surface: multi-select + split / move.
class ImageSetArtworkPageManageBody extends ConsumerStatefulWidget {
  const ImageSetArtworkPageManageBody({
    super.key,
    required this.libraryId,
    required this.imageSetId,
    required this.artwork,
    required this.imageById,
  });

  final String libraryId;
  final String imageSetId;
  final ImageSetArtwork artwork;
  final Map<String, ImageSetImage> imageById;

  @override
  ConsumerState<ImageSetArtworkPageManageBody> createState() =>
      _ImageSetArtworkPageManageBodyState();
}

class _ImageSetArtworkPageManageBodyState
    extends ConsumerState<ImageSetArtworkPageManageBody> {
  final Set<String> _selectedPageIds = <String>{};

  ImageSetArtworkScope get _scope =>
      (libraryId: widget.libraryId, imageSetId: widget.imageSetId);

  List<String> get _pagesInOrder => <String>[
    for (final String id in widget.artwork.pageImageIds)
      if (_selectedPageIds.contains(id)) id,
  ];

  void _togglePage(String pageId) => setState(() {
    if (!_selectedPageIds.remove(pageId)) {
      _selectedPageIds.add(pageId);
    }
  });

  void _clearSelection() => setState(() => _selectedPageIds.clear());

  Future<void> _splitPages(List<String> pageIds) async {
    final AppLocalizations l10n = context.l10n;
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.artworkSplitTitle,
      content: Text(l10n.artworkSplitHint(pageIds.length)),
      confirmLabel: l10n.artworkSplitConfirm,
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await ref
          .read(imageSetReorganizeArtworkProvider)
          .split(
            libraryId: widget.libraryId,
            artworkId: widget.artwork.artworkId,
            pageImageIds: pageIds,
          );
      if (mounted) {
        _clearSelection();
        showSuccessSnackbar(context, l10n.artworkSplitDone);
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  Future<void> _movePages(List<String> pageIds) async {
    final AppLocalizations l10n = context.l10n;
    final List<ImageSetArtwork> all =
        ref.read(imageSetArtworksProvider(_scope)).asData?.value ??
        const <ImageSetArtwork>[];
    final List<ImageSetArtwork> targets = <ImageSetArtwork>[
      for (final ImageSetArtwork a in all)
        if (a.artworkId != widget.artwork.artworkId) a,
    ];
    final ImageSetArtwork? target = await M3EBottomSheet.show<ImageSetArtwork>(
      context,
      theme: M3ETheme.of(context).bottomSheetTheme,
      builder: (BuildContext sheetContext) => ImageSetArtworkMoveTargetList(
        title: l10n.artworkMoveTitle,
        emptyLabel: l10n.artworkMoveNoTargets,
        targets: targets,
      ),
    );
    if (target == null || !mounted) {
      return;
    }
    final bool emptiesSource =
        pageIds.length == widget.artwork.pageImageIds.length;
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.artworkMoveConfirmTitle,
      content: Text(
        emptiesSource
            ? '${l10n.artworkMoveConfirmContent(pageIds.length, target.title)}\n'
                  '${l10n.artworkMoveEmptiesSource}'
            : l10n.artworkMoveConfirmContent(pageIds.length, target.title),
      ),
      confirmLabel: l10n.artworkMoveConfirm,
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await ref
          .read(imageSetReorganizeArtworkProvider)
          .move(
            libraryId: widget.libraryId,
            fromArtworkId: widget.artwork.artworkId,
            toArtworkId: target.artworkId,
            pageImageIds: pageIds,
          );
      if (!mounted) {
        return;
      }
      showSuccessSnackbar(context, l10n.artworkMoveDone);
      if (emptiesSource) {
        Navigator.of(context).pop(
          const ArtworkPageManageResult(sourceEmptied: true),
        );
      } else {
        _clearSelection();
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final List<String> picked = _pagesInOrder;
    final bool canSplit =
        picked.isNotEmpty && picked.length < widget.artwork.pageImageIds.length;
    final List<String> pageIds = widget.artwork.pageImageIds;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(horizontal: theme.spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${l10n.artworkDetailPagesTitle} · '
                '${l10n.artworkPageCount(pageIds.length)}',
                style: theme.typeScale.titleMedium.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              SizedBox(height: theme.spacing.sm),
              Wrap(
                key: const Key('artworkDetailPageSelectionBar'),
                spacing: theme.spacing.sm,
                runSpacing: theme.spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    l10n.artworkSelectedCount(picked.length),
                    key: const Key('artworkDetailPageSelectedCount'),
                  ),
                  M3EButton(
                    key: const Key('artworkDetailSplit'),
                    onPressed: canSplit ? () => _splitPages(picked) : null,
                    style: M3EButtonStyle.tonal,
                    label: Text(l10n.artworkSplitToNew),
                  ),
                  M3EButton(
                    key: const Key('artworkDetailMove'),
                    onPressed: picked.isNotEmpty
                        ? () => _movePages(picked)
                        : null,
                    style: M3EButtonStyle.tonal,
                    label: Text(l10n.artworkMoveToArtwork),
                  ),
                ],
              ),
              if (picked.length >= pageIds.length)
                Padding(
                  padding: EdgeInsets.only(top: theme.spacing.xs),
                  child: Text(
                    l10n.artworkSplitNeedKeepPage,
                    key: const Key('artworkDetailSplitHint'),
                    style: theme.typeScale.labelMedium.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        Expanded(
          child: CustomScrollView(
            slivers: <Widget>[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  theme.spacing.lg,
                  0,
                  theme.spacing.lg,
                  theme.spacing.lg,
                ),
                sliver: SliverGrid(
                  key: const Key('artworkManagePageGrid'),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: kArtworkPageThumbMaxExtent,
                    childAspectRatio: 2 / 3,
                    crossAxisSpacing: theme.spacing.sm,
                    mainAxisSpacing: theme.spacing.sm,
                  ),
                  delegate: SliverChildBuilderDelegate((
                    BuildContext context,
                    int index,
                  ) {
                    final String pageId = pageIds[index];
                    final bool selected = _selectedPageIds.contains(pageId);
                    return GestureDetector(
                      key: ValueKey<String>('artworkPageCell-$pageId'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _togglePage(pageId),
                      child: Stack(
                        children: <Widget>[
                          Positioned.fill(
                            child: ImageSetLetterboxedPageImage(
                              libraryId: widget.libraryId,
                              image: widget.imageById[pageId],
                            ),
                          ),
                          Positioned(
                            top: theme.spacing.xs,
                            left: theme.spacing.xs,
                            child: Icon(
                              selected
                                  ? Symbols.check_circle
                                  : Symbols.radio_button_unchecked,
                              key: const Key('artworkPageSelectMark'),
                              color: selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  }, childCount: pageIds.length),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
