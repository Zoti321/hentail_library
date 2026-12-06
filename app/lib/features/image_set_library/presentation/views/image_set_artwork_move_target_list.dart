import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 移动目标选择（底部面板）：列出同图集内其他 Artwork。
class ImageSetArtworkMoveTargetList extends StatelessWidget {
  const ImageSetArtworkMoveTargetList({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.targets,
  });

  final String title;
  final String emptyLabel;
  final List<ImageSetArtwork> targets;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: theme.spacing.lg,
                vertical: theme.spacing.sm,
              ),
              child: Text(
                title,
                style: theme.typeScale.titleMedium.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            if (targets.isEmpty)
              Padding(
                padding: EdgeInsets.all(theme.spacing.lg),
                child: Text(emptyLabel),
              ),
            for (final ImageSetArtwork target in targets)
              ListTile(
                key: ValueKey<String>('artworkMoveTarget-${target.artworkId}'),
                title: Text(target.title),
                onTap: () => Navigator.of(context).pop(target),
              ),
          ],
        ),
      ),
    );
  }
}
