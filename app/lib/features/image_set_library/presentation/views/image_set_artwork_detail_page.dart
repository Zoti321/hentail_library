import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_metadata.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_page_grid.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Artwork 详情：标题 / 外链 / Tag·Parody·Character 编辑，页面网格，所属 Image set 入口。
/// 无 Author 编辑入口（ADR-0079 §6）。
class ImageSetArtworkDetailPage extends ConsumerStatefulWidget {
  const ImageSetArtworkDetailPage({
    super.key,
    required this.libraryId,
    required this.imageSet,
    required this.artworkId,
  });

  final String libraryId;
  final ImageSet imageSet;
  final String artworkId;

  @override
  ConsumerState<ImageSetArtworkDetailPage> createState() =>
      _ImageSetArtworkDetailPageState();
}

class _ImageSetArtworkDetailPageState
    extends ConsumerState<ImageSetArtworkDetailPage> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _linkCtrl = TextEditingController();
  String? _seededId;
  String _savedTitle = '';
  List<String> _savedLinks = const <String>[];
  List<String> _links = const <String>[];
  String? _linkError;
  bool _savingTitle = false;
  bool _savingLinks = false;
  bool _pageSelecting = false;
  final Set<String> _selectedPageIds = <String>{};

  ImageSetArtworkKey get _artworkKey =>
      (libraryId: widget.libraryId, artworkId: widget.artworkId);

  ImageSetArtworkScope get _scope =>
      (libraryId: widget.libraryId, imageSetId: widget.imageSet.imageSetId);

  @override
  void dispose() {
    _titleCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  /// 首次拿到 Artwork 时灌入草稿；之后目录刷新不覆盖用户正在编辑的内容。
  void _seed(ImageSetArtwork artwork) {
    if (_seededId == artwork.artworkId) {
      return;
    }
    _seededId = artwork.artworkId;
    _savedTitle = artwork.title;
    _titleCtrl.text = artwork.title;
    _savedLinks = List<String>.of(artwork.links);
    _links = List<String>.of(artwork.links);
  }

  bool get _titleDirty {
    final String title = _titleCtrl.text.trim();
    return title.isNotEmpty && title != _savedTitle;
  }

  bool get _linksDirty => !_sameList(_links, _savedLinks);

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  Future<void> _saveTitle() async {
    final String title = _titleCtrl.text.trim();
    if (_savingTitle || !_titleDirty) {
      return;
    }
    setState(() => _savingTitle = true);
    try {
      await ref
          .read(imageSetEditArtworkProvider)
          .updateTitle(
            libraryId: widget.libraryId,
            artworkId: widget.artworkId,
            title: title,
          );
      if (!mounted) {
        return;
      }
      _savedTitle = title;
      showSuccessSnackbar(context, context.l10n.artworkDetailSaved);
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    } finally {
      if (mounted) {
        setState(() => _savingTitle = false);
      }
    }
  }

  void _addLink() {
    final AppLocalizations l10n = context.l10n;
    final String url = _linkCtrl.text.trim();
    if (url.isEmpty) {
      return;
    }
    final String? error = !ArtworkLinkRules.isValidUrl(url)
        ? l10n.artworkDetailLinkInvalid
        : _links.length >= ArtworkLinkRules.maxLinks
        ? l10n.artworkDetailLinkLimit
        : null;
    if (error != null) {
      setState(() => _linkError = error);
      return;
    }
    setState(() {
      _links = <String>[..._links, url];
      _linkCtrl.clear();
      _linkError = null;
    });
  }

  void _moveLink(int index, int delta) {
    final List<String> next = List<String>.of(_links);
    final String item = next.removeAt(index);
    next.insert(index + delta, item);
    setState(() => _links = next);
  }

  void _removeLink(int index) {
    final List<String> next = List<String>.of(_links)..removeAt(index);
    setState(() => _links = next);
  }

  Future<void> _saveLinks() async {
    if (_savingLinks || !_linksDirty) {
      return;
    }
    final List<String> urls = List<String>.of(_links);
    setState(() => _savingLinks = true);
    try {
      await ref
          .read(imageSetEditArtworkProvider)
          .updateLinks(
            libraryId: widget.libraryId,
            artworkId: widget.artworkId,
            urls: urls,
          );
      if (!mounted) {
        return;
      }
      _savedLinks = urls;
      showSuccessSnackbar(context, context.l10n.artworkDetailSaved);
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    } finally {
      if (mounted) {
        setState(() => _savingLinks = false);
      }
    }
  }

  void _updateFacets(ImageSetArtworkFacets next) =>
      unawaited(_saveFacets(next));

  Future<void> _saveFacets(ImageSetArtworkFacets next) async {
    try {
      await ref
          .read(imageSetEditArtworkProvider)
          .updateFacets(
            libraryId: widget.libraryId,
            artworkId: widget.artworkId,
            facets: next,
          );
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  void _readArtwork(ImageSetArtwork artwork) =>
      ref.read(imageSetReaderEntryCommandProvider)(
        ImageSetReaderEntry(
          libraryId: widget.libraryId,
          imageSetId: widget.imageSet.imageSetId,
          imageSetImageId: artwork.pageImageIds.first,
          index: 0,
          artworkId: artwork.artworkId,
        ),
      );

  void _togglePage(String pageId) => setState(() {
    if (!_selectedPageIds.remove(pageId)) {
      _selectedPageIds.add(pageId);
    }
  });

  void _exitPageSelecting() => setState(() {
    _pageSelecting = false;
    _selectedPageIds.clear();
  });

  Future<void> _splitPages(
    ImageSetArtwork artwork,
    List<String> pageIds,
  ) async {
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
            artworkId: artwork.artworkId,
            pageImageIds: pageIds,
          );
      if (mounted) {
        _exitPageSelecting();
        showSuccessSnackbar(context, l10n.artworkSplitDone);
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  Future<void> _movePages(ImageSetArtwork artwork, List<String> pageIds) async {
    final AppLocalizations l10n = context.l10n;
    final List<ImageSetArtwork> all =
        ref.read(imageSetArtworksProvider(_scope)).asData?.value ??
        const <ImageSetArtwork>[];
    final List<ImageSetArtwork> targets = <ImageSetArtwork>[
      for (final ImageSetArtwork a in all)
        if (a.artworkId != artwork.artworkId) a,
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
    final bool emptiesSource = pageIds.length == artwork.pageImageIds.length;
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
            fromArtworkId: artwork.artworkId,
            toArtworkId: target.artworkId,
            pageImageIds: pageIds,
          );
      if (!mounted) {
        return;
      }
      _exitPageSelecting();
      showSuccessSnackbar(context, l10n.artworkMoveDone);
      if (emptiesSource) {
        Navigator.of(context).maybePop();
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
    final double horizontalInset = PageLayoutSpec.of(context).horizontalInset;
    final AsyncValue<List<ImageSetArtwork>> artworks = ref.watch(
      imageSetArtworksProvider((
        libraryId: widget.libraryId,
        imageSetId: widget.imageSet.imageSetId,
      )),
    );
    final ImageSetArtwork? artwork = artworks.asData?.value
        .where((ImageSetArtwork a) => a.artworkId == widget.artworkId)
        .firstOrNull;
    if (artwork != null && _seededId != artwork.artworkId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _seed(artwork));
        }
      });
    }
    final List<ImageSetImage> images =
        ref
            .watch(
              imageSetImagesProvider((
                libraryId: widget.libraryId,
                imageSetId: widget.imageSet.imageSetId,
              )),
            )
            .asData
            ?.value ??
        const <ImageSetImage>[];
    final ImageSetArtworkFacets facets =
        ref.watch(imageSetArtworkFacetsProvider(_artworkKey)).asData?.value ??
        ImageSetArtworkFacets.empty;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalInset,
                vertical: theme.spacing.sm,
              ),
              child: DetailHeaderBackButton(
                onBack: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(
              child: artwork == null
                  ? _buildPlaceholder(l10n, artworks)
                  : _buildBody(
                      l10n: l10n,
                      theme: theme,
                      horizontalInset: horizontalInset,
                      artwork: artwork,
                      images: images,
                      facets: facets,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(
    AppLocalizations l10n,
    AsyncValue<List<ImageSetArtwork>> artworks,
  ) {
    if (artworks.hasError) {
      return Center(child: Text(appErrorMessage(artworks.error!)));
    }
    if (artworks.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(child: Text(l10n.artworkDetailNotFound));
  }

  Widget _buildBody({
    required AppLocalizations l10n,
    required M3EThemeData theme,
    required double horizontalInset,
    required ImageSetArtwork artwork,
    required List<ImageSetImage> images,
    required ImageSetArtworkFacets facets,
  }) {
    final Map<String, ImageSetImage> imageById = <String, ImageSetImage>{
      for (final ImageSetImage i in images) i.imageSetImageId: i,
    };
    final Widget viewing = _buildViewingArea(l10n, theme, artwork, imageById);
    final Widget metadata = ImageSetArtworkDetailMetadata(
      l10n: l10n,
      theme: theme,
      titleCtrl: _titleCtrl,
      linkCtrl: _linkCtrl,
      links: _links,
      linkError: _linkError,
      facets: facets,
      titleDirty: _titleDirty,
      linksDirty: _linksDirty,
      savingTitle: _savingTitle,
      savingLinks: _savingLinks,
      onTitleChanged: (_) => setState(() {}),
      onSaveTitle: _saveTitle,
      onLinkDraftChanged: (_) => setState(() => _linkError = null),
      onAddLink: _addLink,
      onMoveLink: _moveLink,
      onRemoveLink: _removeLink,
      onSaveLinks: _saveLinks,
      onFacetsChanged: _updateFacets,
    );
    final ImageSetArtworkDetailPageGrid pages = ImageSetArtworkDetailPageGrid(
      l10n: l10n,
      theme: theme,
      libraryId: widget.libraryId,
      artwork: artwork,
      imageById: imageById,
      selecting: _pageSelecting,
      selectedPageIds: _selectedPageIds,
      onToggleSelecting: _pageSelecting
          ? _exitPageSelecting
          : () => setState(() => _pageSelecting = true),
      onTogglePage: _togglePage,
      onSplit: (List<String> ids) => _splitPages(artwork, ids),
      onMove: (List<String> ids) => _movePages(artwork, ids),
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final EdgeInsets padding = EdgeInsets.fromLTRB(
          horizontalInset,
          0,
          horizontalInset,
          theme.spacing.lg,
        );
        if (constraints.maxWidth >= Breakpoints.expanded) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 5,
                child: SingleChildScrollView(
                  key: const Key('artworkDetailLeftColumn'),
                  padding: padding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      viewing,
                      SizedBox(height: theme.spacing.lg),
                      metadata,
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: CustomScrollView(
                  key: const Key('artworkDetailRightColumn'),
                  slivers: <Widget>[
                    SliverPadding(
                      padding: padding,
                      sliver: SliverToBoxAdapter(child: pages.buildHeader()),
                    ),
                    pages.buildPageSliver(
                      padding: EdgeInsets.fromLTRB(
                        horizontalInset,
                        0,
                        horizontalInset,
                        theme.spacing.lg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return CustomScrollView(
          key: const Key('artworkDetailSingleColumn'),
          slivers: <Widget>[
            SliverPadding(
              padding: padding,
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    viewing,
                    SizedBox(height: theme.spacing.lg),
                    metadata,
                    SizedBox(height: theme.spacing.lg),
                    pages.buildHeader(),
                  ],
                ),
              ),
            ),
            pages.buildPageSliver(
              padding: EdgeInsets.fromLTRB(
                horizontalInset,
                0,
                horizontalInset,
                theme.spacing.lg,
              ),
            ),
          ],
        );
      },
    );
  }

  /// 观看区：封面（首页）+ 阅读入口 + 所属 Image set 入口。
  Widget _buildViewingArea(
    AppLocalizations l10n,
    M3EThemeData theme,
    ImageSetArtwork artwork,
    Map<String, ImageSetImage> imageById,
  ) {
    final ImageSetImage? cover = imageById[artwork.coverImageId];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: ImageSetLetterboxedPageImage(
              libraryId: widget.libraryId,
              image: cover,
              variant: ComicCoverPlaceholderVariant.detail,
            ),
          ),
        ),
        SizedBox(height: theme.spacing.md),
        Row(
          children: <Widget>[
            M3EButton(
              key: const Key('artworkDetailRead'),
              onPressed: () => _readArtwork(artwork),
              style: M3EButtonStyle.filled,
              label: Text(l10n.artworkReadThis),
            ),
            SizedBox(width: theme.spacing.md),
            Expanded(
              child: InkWell(
                key: const Key('artworkDetailImageSetEntry'),
                borderRadius: BorderRadius.circular(context.tokens.radius.md),
                onTap: () => ref
                    .read(appNavigatorProvider)
                    .pushImageSetDetail(
                      widget.libraryId,
                      widget.imageSet.imageSetId,
                    ),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: theme.spacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        l10n.artworkDetailImageSet,
                        style: theme.typeScale.labelMedium.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        widget.imageSet.name,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typeScale.bodyLarge.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
