import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_facet_multi_select_field.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Artwork 详情左侧：标题 / 外链 / Tag·Parody·Character。
class ImageSetArtworkDetailMetadata extends StatelessWidget {
  const ImageSetArtworkDetailMetadata({
    super.key,
    required this.l10n,
    required this.theme,
    required this.titleCtrl,
    required this.linkCtrl,
    required this.links,
    required this.linkError,
    required this.facets,
    required this.titleDirty,
    required this.linksDirty,
    required this.savingTitle,
    required this.savingLinks,
    required this.onTitleChanged,
    required this.onSaveTitle,
    required this.onLinkDraftChanged,
    required this.onAddLink,
    required this.onMoveLink,
    required this.onRemoveLink,
    required this.onSaveLinks,
    required this.onFacetsChanged,
  });

  final AppLocalizations l10n;
  final M3EThemeData theme;
  final TextEditingController titleCtrl;
  final TextEditingController linkCtrl;
  final List<String> links;
  final String? linkError;
  final ImageSetArtworkFacets facets;
  final bool titleDirty;
  final bool linksDirty;
  final bool savingTitle;
  final bool savingLinks;
  final ValueChanged<String> onTitleChanged;
  final VoidCallback onSaveTitle;
  final ValueChanged<String> onLinkDraftChanged;
  final VoidCallback onAddLink;
  final void Function(int index, int delta) onMoveLink;
  final ValueChanged<int> onRemoveLink;
  final VoidCallback onSaveLinks;
  final ValueChanged<ImageSetArtworkFacets> onFacetsChanged;

  @override
  Widget build(BuildContext context) {
    final bool canSaveTitle = titleDirty && !savingTitle;
    final bool canSaveLinks = linksDirty && !savingLinks;
    final bool linkLimitReached = links.length >= ArtworkLinkRules.maxLinks;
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
                controller: titleCtrl,
                onChanged: onTitleChanged,
                onSubmitted: (_) => onSaveTitle(),
                errorText: titleCtrl.text.trim().isEmpty
                    ? l10n.artworkDetailTitleEmpty
                    : null,
              ),
            ),
            SizedBox(width: theme.spacing.sm),
            M3EButton(
              key: const Key('artworkDetailSaveTitle'),
              onPressed: canSaveTitle ? onSaveTitle : null,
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
        if (links.isEmpty)
          Text(
            l10n.artworkDetailLinksEmpty,
            style: theme.typeScale.bodyMedium.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (int i = 0; i < links.length; i++)
          Row(
            key: ValueKey<String>('artworkLinkRow-$i'),
            children: <Widget>[
              Expanded(
                child: Text(
                  links[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _linkAction(
                tooltip: l10n.artworkDetailMoveUp,
                icon: Symbols.arrow_upward,
                onPressed: i > 0 ? () => onMoveLink(i, -1) : null,
              ),
              _linkAction(
                tooltip: l10n.artworkDetailMoveDown,
                icon: Symbols.arrow_downward,
                onPressed: i < links.length - 1 ? () => onMoveLink(i, 1) : null,
              ),
              _linkAction(
                tooltip: l10n.artworkDetailRemoveLink,
                icon: Symbols.close,
                onPressed: () => onRemoveLink(i),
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
                controller: linkCtrl,
                enabled: !linkLimitReached,
                onChanged: onLinkDraftChanged,
                onSubmitted: (_) => onAddLink(),
                errorText: linkError,
              ),
            ),
            SizedBox(width: theme.spacing.sm),
            M3EButton(
              key: const Key('artworkDetailAddLink'),
              onPressed: linkLimitReached ? null : onAddLink,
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
            onPressed: canSaveLinks ? onSaveLinks : null,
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
        _facetField(ImageSetNamedFacetKind.tag, l10n.metadataTabTags),
        _facetField(ImageSetNamedFacetKind.parody, l10n.metadataTabParodies),
        _facetField(
          ImageSetNamedFacetKind.character,
          l10n.metadataTabCharacters,
        ),
      ],
    );
  }

  /// Artwork 仅 Tag / Parody / Character；Author 为 Image set 级，不在此出现。
  Widget _facetField(ImageSetNamedFacetKind kind, String label) {
    final List<String> selected = _facetValues(facets, kind);
    return Padding(
      padding: EdgeInsets.only(bottom: theme.spacing.sm),
      child: ImageSetFacetMultiSelectField(
        key: ValueKey<String>('artworkFacet-${kind.name}'),
        kind: kind,
        label: label,
        selectedNames: selected,
        onAdd: (String name) {
          if (selected.contains(name)) {
            return;
          }
          onFacetsChanged(
            _withFacet(facets, kind, <String>[...selected, name]),
          );
        },
        onRemove: (String name) => onFacetsChanged(
          _withFacet(
            facets,
            kind,
            selected.where((String s) => s != name).toList(),
          ),
        ),
        onClearAll: selected.isEmpty
            ? null
            : () => onFacetsChanged(_withFacet(facets, kind, const <String>[])),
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
