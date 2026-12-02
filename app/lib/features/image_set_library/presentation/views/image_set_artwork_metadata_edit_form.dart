import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_facet_multi_select_field.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/patterns/metadata_edit/metadata_edit_actions.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Artwork 元数据编辑表（标题 / 外链 / Tag·Parody·Character）；供 adaptive dialog 使用。
class ImageSetArtworkMetadataEditForm extends ConsumerStatefulWidget {
  const ImageSetArtworkMetadataEditForm({
    super.key,
    required this.libraryId,
    required this.artwork,
    required this.initialFacets,
    this.presentation = MetadataEditPresentation.labFormBody,
  });

  final String libraryId;
  final ImageSetArtwork artwork;
  final ImageSetArtworkFacets initialFacets;
  final MetadataEditPresentation presentation;

  @override
  ConsumerState<ImageSetArtworkMetadataEditForm> createState() =>
      ImageSetArtworkMetadataEditFormState();
}

class ImageSetArtworkMetadataEditFormState
    extends ConsumerState<ImageSetArtworkMetadataEditForm>
    implements MetadataEditSaveActions {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _linkCtrl;
  late List<String> _links;
  late ImageSetArtworkFacets _facets;
  String? _linkError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.artwork.title);
    _linkCtrl = TextEditingController();
    _links = List<String>.of(widget.artwork.links);
    _facets = widget.initialFacets;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  bool get _titleDirty {
    final String title = _titleCtrl.text.trim();
    return title.isNotEmpty && title != widget.artwork.title;
  }

  bool get _linksDirty => !_sameList(_links, widget.artwork.links);

  bool get _facetsDirty =>
      !_sameList(_facets.tags, widget.initialFacets.tags) ||
      !_sameList(_facets.parodies, widget.initialFacets.parodies) ||
      !_sameList(_facets.characters, widget.initialFacets.characters);

  bool get _dirty => _titleDirty || _linksDirty || _facetsDirty;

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

  @override
  Future<void> saveAndPop() => _save();

  Future<void> _save() async {
    final AppLocalizations l10n = context.l10n;
    final String title = _titleCtrl.text.trim();
    if (_saving || title.isEmpty) {
      setState(() {});
      return;
    }
    if (!_dirty) {
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
      return;
    }
    setState(() => _saving = true);
    try {
      final EditImageSetArtworkUseCase edit = ref.read(
        imageSetEditArtworkProvider,
      );
      if (_titleDirty) {
        await edit.updateTitle(
          libraryId: widget.libraryId,
          artworkId: widget.artwork.artworkId,
          title: title,
        );
      }
      if (_linksDirty) {
        await edit.updateLinks(
          libraryId: widget.libraryId,
          artworkId: widget.artwork.artworkId,
          urls: List<String>.of(_links),
        );
      }
      if (_facetsDirty) {
        await edit.updateFacets(
          libraryId: widget.libraryId,
          artworkId: widget.artwork.artworkId,
          facets: _facets,
        );
      }
      if (!mounted) {
        return;
      }
      showSuccessSnackbar(context, l10n.artworkDetailSaved);
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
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
    setState(() => _links = List<String>.of(_links)..removeAt(index));
  }

  void _setFacets(ImageSetArtworkFacets next) => setState(() => _facets = next);

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final WindowSizeClass sizeClass = windowSizeClassOf(context);
    final double gap = MetadataEditFormMetrics.sectionGap(sizeClass);
    final bool linkLimitReached = _links.length >= ArtworkLinkRules.maxLinks;

    final Widget body = ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        OutlinedTextField(
          key: const Key('artworkDetailTitleField'),
          label: l10n.artworkDetailTitleLabel,
          controller: _titleCtrl,
          onChanged: (_) => setState(() {}),
          errorText: _titleCtrl.text.trim().isEmpty
              ? l10n.artworkDetailTitleEmpty
              : null,
        ),
        SizedBox(height: gap),
        Text(
          l10n.artworkDetailLinksTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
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
        SizedBox(height: gap),
        Text(
          l10n.artworkDetailFacetsTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        _facetField(ImageSetNamedFacetKind.tag, l10n.metadataTabTags),
        _facetField(ImageSetNamedFacetKind.parody, l10n.metadataTabParodies),
        _facetField(
          ImageSetNamedFacetKind.character,
          l10n.metadataTabCharacters,
        ),
      ],
    );

    return MetadataEditSurface(
      title: l10n.artworkMetadataEditTitle,
      presentation: widget.presentation,
      saving: _saving,
      saveEnabled: _dirty && _titleCtrl.text.trim().isNotEmpty,
      onCancel: () {
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }
      },
      onSave: () => _save(),
      body: body,
    );
  }

  Widget _facetField(ImageSetNamedFacetKind kind, String label) {
    final List<String> selected = switch (kind) {
      ImageSetNamedFacetKind.tag => _facets.tags,
      ImageSetNamedFacetKind.parody => _facets.parodies,
      ImageSetNamedFacetKind.character => _facets.characters,
      ImageSetNamedFacetKind.author => const <String>[],
    };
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
          _setFacets(_withFacet(_facets, kind, <String>[...selected, name]));
        },
        onRemove: (String name) => _setFacets(
          _withFacet(
            _facets,
            kind,
            selected.where((String s) => s != name).toList(),
          ),
        ),
        onClearAll: selected.isEmpty
            ? null
            : () => _setFacets(_withFacet(_facets, kind, const <String>[])),
      ),
    );
  }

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

  static Widget _linkAction({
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
}
