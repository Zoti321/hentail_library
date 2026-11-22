import 'package:flutter/material.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/library_browse/presentation/author/widgets/fanbox_brand_icon.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:simple_icons/simple_icons.dart';

/// Brand / generic leading glyph for an [AuthorLinkPlatform] chip.
class AuthorLinkPlatformIcon extends StatelessWidget {
  const AuthorLinkPlatformIcon({
    super.key,
    required this.platform,
    this.size = 16,
  });

  final AuthorLinkPlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    return switch (platform) {
      AuthorLinkPlatform.pixiv => Icon(SimpleIcons.pixiv, size: size),
      AuthorLinkPlatform.x => Icon(SimpleIcons.x, size: size),
      AuthorLinkPlatform.patreon => Icon(SimpleIcons.patreon, size: size),
      AuthorLinkPlatform.fanbox => FanboxBrandIcon(size: size),
      AuthorLinkPlatform.discord => Icon(SimpleIcons.discord, size: size),
      AuthorLinkPlatform.other => Icon(LucideIcons.globe, size: size),
    };
  }
}
