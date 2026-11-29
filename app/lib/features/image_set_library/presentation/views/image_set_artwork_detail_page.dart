import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_facet_multi_select_field.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_image_tile.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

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

  ImageSetArtworkKey get _artworkKey =>
      (libraryId: widget.libraryId, artworkId: widget.artworkId);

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
    final Widget metadata = _buildMetadata(l10n, theme, facets);
    final Widget pages = _buildPageGrid(l10n, theme, artwork, imageById);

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
                child: SingleChildScrollView(
                  key: const Key('artworkDetailRightColumn'),
                  padding: padding,
                  child: pages,
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          key: const Key('artworkDetailSingleColumn'),
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              viewing,
              SizedBox(height: theme.spacing.lg),
              metadata,
              SizedBox(height: theme.spacing.lg),
              pages,
            ],
          ),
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
            child: cover == null
                ? ColoredBox(color: theme.colorScheme.surfaceContainerHighest)
                : ImageSetImageTile(libraryId: widget.libraryId, image: cover),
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

  Widget _buildMetadata(
    AppLocalizations l10n,
    M3EThemeData theme,
    ImageSetArtworkFacets facets,
  ) {
    final bool canSaveTitle = _titleDirty && !_savingTitle;
    final bool canSaveLinks = _linksDirty && !_savingLinks;
    final bool linkLimitReached = _links.length >= ArtworkLinkRules.maxLinks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.artworkDetailTitleLabel,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedTextField(
                key: const Key('artworkDetailTitleField'),
                label: l10n.artworkDetailTitleLabel,
                controller: _titleCtrl,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _saveTitle(),
                errorText: _titleCtrl.text.trim().isEmpty
                    ? l10n.artworkDetailTitleEmpty
                    : null,
              ),
            ),
            SizedBox(width: theme.spacing.sm),
            M3EButton(
              key: const Key('artworkDetailSaveTitle'),
              onPressed: canSaveTitle ? _saveTitle : null,
              style: M3EButtonStyle.tonal,
              label: Text(l10n.artworkDetailSave),
            ),
          ],
        ),
        SizedBox(height: theme.spacing.lg),
        Text(
          l10n.artworkDetailLinksTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        if (_links.isEmpty)
          Text(
            l10n.artworkDetailLinksEmpty,
            style: theme.typeScale.bodyMedium.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (int i = 0; i < _links.length; i++)
          Row(
            key: ValueKey<String>('artworkLinkRow-$i'),
            children: <Widget>[
              Expanded(
                child: Text(
                  _links[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _linkAction(
                tooltip: l10n.artworkDetailMoveUp,
                icon: Symbols.arrow_upward,
                onPressed: i > 0 ? () => _moveLink(i, -1) : null,
              ),
              _linkAction(
                tooltip: l10n.artworkDetailMoveDown,
                icon: Symbols.arrow_downward,
                onPressed: i < _links.length - 1 ? () => _moveLink(i, 1) : null,
              ),
              _linkAction(
                tooltip: l10n.artworkDetailRemoveLink,
                icon: Symbols.close,
                onPressed: () => _removeLink(i),
              ),
            ],
          ),
        SizedBox(height: theme.spacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedTextField(
                key: const Key('artworkDetailLinkField'),
                label: l10n.artworkDetailLinksTitle,
                hintText: l10n.artworkDetailLinkHint,
                controller: _linkCtrl,
                enabled: !linkLimitReached,
                onChanged: (_) => setState(() => _linkError = null),
                onSubmitted: (_) => _addLink(),
                errorText: _linkError,
              ),
            ),
            SizedBox(width: theme.spacing.sm),
            M3EButton(
              key: const Key('artworkDetailAddLink'),
              onPressed: linkLimitReached ? null : _addLink,
              style: M3EButtonStyle.tonal,
              label: Text(l10n.commonAdd),
            ),
          ],
        ),
        SizedBox(height: theme.spacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: M3EButton(
            key: const Key('artworkDetailSaveLinks'),
            onPressed: canSaveLinks ? _saveLinks : null,
            style: M3EButtonStyle.filled,
            label: Text(l10n.artworkDetailSave),
          ),
        ),
        SizedBox(height: theme.spacing.lg),
        Text(
          l10n.artworkDetailFacetsTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        _facetField(ImageSetNamedFacetKind.tag, l10n.metadataTabTags, facets),
        _facetField(
          ImageSetNamedFacetKind.parody,
          l10n.metadataTabParodies,
          facets,
        ),
        _facetField(
          ImageSetNamedFacetKind.character,
          l10n.metadataTabCharacters,
          facets,
        ),
      ],
    );
  }

  /// Artwork 仅 Tag / Parody / Character；Author 为 Image set 级，不在此出现。
  Widget _facetField(
    ImageSetNamedFacetKind kind,
    String label,
    ImageSetArtworkFacets facets,
  ) {
    final List<String> selected = _facetValues(facets, kind);
    return Padding(
      padding: EdgeInsets.only(bottom: M3ETheme.of(context).spacing.sm),
      child: ImageSetFacetMultiSelectField(
        key: ValueKey<String>('artworkFacet-${kind.name}'),
        kind: kind,
        label: label,
        selectedNames: selected,
        onAdd: (String name) {
          if (selected.contains(name)) {
            return;
          }
          _updateFacets(_withFacet(facets, kind, <String>[...selected, name]));
        },
        onRemove: (String name) => _updateFacets(
          _withFacet(
            facets,
            kind,
            selected.where((String s) => s != name).toList(),
          ),
        ),
        onClearAll: selected.isEmpty
            ? null
            : () => _updateFacets(_withFacet(facets, kind, const <String>[])),
      ),
    );
  }

  static List<String> _facetValues(
    ImageSetArtworkFacets facets,
    ImageSetNamedFacetKind kind,
  ) => switch (kind) {
    ImageSetNamedFacetKind.tag => facets.tags,
    ImageSetNamedFacetKind.parody => facets.parodies,
    ImageSetNamedFacetKind.character => facets.characters,
    ImageSetNamedFacetKind.author => const <String>[],
  };

  static ImageSetArtworkFacets _withFacet(
    ImageSetArtworkFacets facets,
    ImageSetNamedFacetKind kind,
    List<String> values,
  ) => switch (kind) {
    ImageSetNamedFacetKind.tag => ImageSetArtworkFacets(
      tags: values,
      parodies: facets.parodies,
      characters: facets.characters,
    ),
    ImageSetNamedFacetKind.parody => ImageSetArtworkFacets(
      tags: facets.tags,
      parodies: values,
      characters: facets.characters,
    ),
    ImageSetNamedFacetKind.character => ImageSetArtworkFacets(
      tags: facets.tags,
      parodies: facets.parodies,
      characters: values,
    ),
    ImageSetNamedFacetKind.author => facets,
  };

  Widget _linkAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) => M3EIconButton(
    icon: Icon(icon),
    variant: M3EIconButtonVariant.standard,
    size: M3EIconButtonSize.md,
    tooltip: tooltip,
    onPressed: onPressed,
  );

  Widget _buildPageGrid(
    AppLocalizations l10n,
    M3EThemeData theme,
    ImageSetArtwork artwork,
    Map<String, ImageSetImage> imageById,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${l10n.artworkDetailPagesTitle} · '
          '${l10n.artworkPageCount(artwork.pageImageIds.length)}',
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        Wrap(
          key: const Key('artworkDetailPageGrid'),
          spacing: theme.spacing.sm,
          runSpacing: theme.spacing.sm,
          children: <Widget>[
            for (final String pageId in artwork.pageImageIds)
              SizedBox(
                width: 120,
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: imageById[pageId] == null
                      ? ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                        )
                      : ImageSetImageTile(
                          libraryId: widget.libraryId,
                          image: imageById[pageId]!,
                          compactWidth: 120,
                        ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
