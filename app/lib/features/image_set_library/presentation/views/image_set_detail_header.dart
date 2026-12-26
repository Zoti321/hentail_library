import 'package:eromi/features/comic_metadata/public/ui/owner_chip_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/image_set_library/domain/image_set_facets.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_cover.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/domain/models/value_objects/author_ref.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/patterns/shared/detail_metadata_chip_rows.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Chips shown per facet group before 更多 expands the rest.
const int kImageSetFacetPreviewCount = 8;

/// Image set detail chrome: cover, title, count, read-all, facet chips.
///
/// Unbound Author / Tag / Parody / Character rows are omitted (no Comic
/// metadata binding and no empty placeholders). Each group shows its first
/// [kImageSetFacetPreviewCount] values; 更多 / 收起 toggles the rest.
class ImageSetDetailHeader extends ConsumerStatefulWidget {
  const ImageSetDetailHeader({
    super.key,
    required this.libraryId,
    required this.imageSetId,
    required this.title,
    required this.imageCount,
    this.onReadAll,
  });

  final String libraryId;
  final String imageSetId;
  final String title;
  final int imageCount;

  /// Shown beside the cover (title column) when non-null.
  final VoidCallback? onReadAll;

  @override
  ConsumerState<ImageSetDetailHeader> createState() =>
      _ImageSetDetailHeaderState();
}

class _ImageSetDetailHeaderState extends ConsumerState<ImageSetDetailHeader> {
  bool _expanded = false;

  List<T> _preview<T>(List<T> all) =>
      _expanded ? all : all.take(kImageSetFacetPreviewCount).toList();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ESpacing spacing = theme.spacing;
    final ImageSetFacets? facets = ref
        .watch(imageSetFacetsProvider(widget.imageSetId))
        .asData
        ?.value;

    final List<int> groupSizes = facets == null
        ? const <int>[]
        : <int>[
            facets.tags.length,
            facets.parodies.length,
            facets.characters.length,
          ];
    final int hiddenCount = groupSizes.fold<int>(
      0,
      (int sum, int n) =>
          sum +
          (n > kImageSetFacetPreviewCount ? n - kImageSetFacetPreviewCount : 0),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              key: const Key('imageSetDetailCover'),
              width: 168,
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: ImageSetCover(
                  libraryId: widget.libraryId,
                  imageSetId: widget.imageSetId,
                ),
              ),
            ),
            SizedBox(width: spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.title,
                    style: theme.typeScale.titleLarge.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  SizedBox(height: spacing.xs),
                  Text(
                    l10n.imageSetDetailImageCount(widget.imageCount),
                    style: theme.typeScale.bodyMedium.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (widget.onReadAll != null) ...<Widget>[
                    SizedBox(height: spacing.md),
                    M3EButton.icon(
                      key: const Key('imageSetDetailReadAll'),
                      onPressed: widget.onReadAll,
                      icon: const Icon(Icons.menu_book, size: 18),
                      label: Text(l10n.imageSetReadAll),
                      style: M3EButtonStyle.filled,
                      size: M3EButtonSize.sm,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (facets != null && facets.authors.isNotEmpty)
          DetailMetadataChipRows(
            authors: facets.authors.map((n) => AuthorRef(name: n)).toList(),
          ),
        OwnerChipRows(
          kind: 'ImageSet',
          ownerId: widget.imageSetId,
          libraryId: widget.libraryId,
          fallback: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (facets != null && !facets.isEmpty) ...<Widget>[
                SizedBox(height: spacing.md),
                DetailMetadataChipRows(
                  parodies: _preview(facets.parodies),
                  characters: _preview(facets.characters),
                  tags: _preview(facets.tags),
                ),
                if (hiddenCount > 0)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: const Key('imageSetFacetMoreToggle'),
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(
                        _expanded
                            ? l10n.imageSetFacetLess
                            : l10n.imageSetFacetMore(hiddenCount),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
