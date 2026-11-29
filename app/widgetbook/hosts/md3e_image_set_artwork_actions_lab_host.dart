import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_actions.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// Lab / Widgetbook：Artwork 动作面板（移动端底部面板内容 / 桌面菜单共用同一动作定义）。
class ImageSetArtworkActionsLabHost extends StatelessWidget {
  const ImageSetArtworkActionsLabHost({super.key});

  @override
  Widget build(BuildContext context) {
    return ImageSetArtworkActionList(
      title: 'Work One',
      actions: imageSetArtworkActions(
        l10n: context.l10n,
        onRead: () {},
        onEdit: () {},
        onTrash: () {},
      ),
    );
  }
}
