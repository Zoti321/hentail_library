import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

enum ImageSetArtworkEmptyKind { noImages, allTrashed, noArtworks }

/// Detail grid empty states (A1): no images, every Artwork trashed, or images not yet organized.
class ImageSetArtworkEmptyState extends StatelessWidget {
  const ImageSetArtworkEmptyState({
    super.key,
    required this.kind,
    this.onAddImages,
  });

  final ImageSetArtworkEmptyKind kind;

  /// Next-step action for [ImageSetArtworkEmptyKind.noImages]; null hides the button.
  final VoidCallback? onAddImages;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final (String title, String? hint) = switch (kind) {
      ImageSetArtworkEmptyKind.noImages => (l10n.imageSetDetailEmpty, null),
      ImageSetArtworkEmptyKind.allTrashed => (
        l10n.artworkEmptyAllTrashed,
        l10n.artworkEmptyAllTrashedHint,
      ),
      ImageSetArtworkEmptyKind.noArtworks => (
        l10n.artworkEmptyNoArtworks,
        l10n.artworkEmptyNoArtworksHint,
      ),
    };
    return Padding(
      padding: EdgeInsets.symmetric(vertical: theme.spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title,
            key: Key('imageSetArtworkEmpty-${kind.name}'),
            textAlign: TextAlign.center,
            style: theme.typeScale.titleMedium.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (hint != null) ...<Widget>[
            SizedBox(height: theme.spacing.sm),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: theme.typeScale.bodyMedium.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (onAddImages != null) ...<Widget>[
            SizedBox(height: theme.spacing.md),
            M3EButton(
              onPressed: onAddImages,
              style: M3EButtonStyle.tonal,
              label: Text(l10n.imageSetMutationCopyImages),
            ),
          ],
        ],
      ),
    );
  }
}
