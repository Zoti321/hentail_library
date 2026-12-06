import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Artwork 动作定义：桌面右键 [M3EMenu] 与移动端长按 [M3EBottomSheet] 共用，全仓仅此一处。
class ImageSetArtworkAction {
  const ImageSetArtworkAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.isDestructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool isDestructive;
}

List<ImageSetArtworkAction> imageSetArtworkActions({
  required AppLocalizations l10n,
  required VoidCallback onRead,
  required VoidCallback onEdit,
  required VoidCallback onTrash,
}) => <ImageSetArtworkAction>[
  ImageSetArtworkAction(
    label: l10n.artworkReadThis,
    icon: Symbols.menu_book,
    onPressed: onRead,
  ),
  ImageSetArtworkAction(
    label: l10n.artworkEdit,
    icon: Symbols.edit,
    onPressed: onEdit,
  ),
  ImageSetArtworkAction(
    label: l10n.artworkTrash,
    icon: Symbols.delete,
    onPressed: onTrash,
    isDestructive: true,
  ),
];

/// 桌面：鼠标右键弹出 [M3EMenu]。
Future<void> showImageSetArtworkPointerMenu({
  required BuildContext context,
  required Offset globalPosition,
  required List<ImageSetArtworkAction> actions,
}) => showPointerContextMenu<void>(
  context: context,
  globalPosition: globalPosition,
  children: <M3EMenuNode>[
    for (final ImageSetArtworkAction action in actions)
      M3EMenuEntry(
        label: action.label,
        leading: Icon(action.icon),
        isDestructive: action.isDestructive,
        onPressed: action.onPressed,
      ),
  ],
);

/// 移动端：长按弹出底部面板，标题为作品名。
Future<void> showImageSetArtworkActionSheet({
  required BuildContext context,
  required String title,
  required List<ImageSetArtworkAction> actions,
}) => M3EBottomSheet.show<void>(
  context,
  theme: M3ETheme.of(context).bottomSheetTheme,
  builder: (BuildContext sheetContext) => ImageSetArtworkActionList(
    title: title,
    actions: actions,
    onSelected: (ImageSetArtworkAction action) {
      Navigator.of(sheetContext).pop();
      action.onPressed();
    },
  ),
);

/// 底部面板内容；Widgetbook 直接复用以检视动作状态。
class ImageSetArtworkActionList extends StatelessWidget {
  const ImageSetArtworkActionList({
    super.key,
    this.title,
    required this.actions,
    this.onSelected,
  });

  final String? title;
  final List<ImageSetArtworkAction> actions;
  final ValueChanged<ImageSetArtworkAction>? onSelected;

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
            if (title != null)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: theme.spacing.lg,
                  vertical: theme.spacing.sm,
                ),
                child: Text(
                  title!,
                  style: theme.typeScale.titleMedium.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            for (final ImageSetArtworkAction action in actions)
              ListTile(
                key: ValueKey<String>('imageSetArtworkAction-${action.label}'),
                leading: Icon(action.icon),
                title: Text(action.label),
                onTap: () => onSelected == null
                    ? action.onPressed()
                    : onSelected!(action),
              ),
          ],
        ),
      ),
    );
  }
}
