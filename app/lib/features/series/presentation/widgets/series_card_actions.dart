import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/series/domain/series.dart';
import 'package:eromi/features/series/presentation/actions/series_metadata_edit_presenters.dart';
import 'package:eromi/features/series/presentation/providers/series_repository_providers.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/application/errors/app_exception.dart';
import 'package:eromi/shared/presentation/providers/file_explorer_providers.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 库页系列卡面最小只读投影（record）。
typedef SeriesCardProjection = ({String seriesId, String name});

/// Desktop Series actions share a hover/focus button, pointer context menu and
/// keyboard menu. Mobile cards retain their existing primary action.
///
/// 与 [ComicCardActions] 同构：选择模式下 [enabled] 为 false 时不弹菜单。
class SeriesCardActions extends ConsumerStatefulWidget {
  const SeriesCardActions({
    super.key,
    required this.seriesId,
    required this.name,
    required this.child,
    this.enabled = true,
  });

  SeriesCardActions.fromBrowse({
    super.key,
    required SeriesCardProjection item,
    required this.child,
    this.enabled = true,
  }) : seriesId = item.seriesId,
       name = item.name;

  final String seriesId;
  final String name;
  final Widget child;

  /// 选择模式下设为 false，桌面端右键不弹出操作菜单。
  final bool enabled;

  @override
  ConsumerState<SeriesCardActions> createState() => _SeriesCardActionsState();
}

class _SeriesCardActionsState extends ConsumerState<SeriesCardActions> {
  final FocusNode _cardFocus = FocusNode(skipTraversal: true);
  bool _hovering = false;
  bool _focused = false;
  bool _menuOpen = false;

  @override
  void dispose() {
    _cardFocus.dispose();
    super.dispose();
  }

  bool get _desktop => switch (Theme.of(context).platform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || !_desktop) {
      return widget.child;
    }
    return Focus(
      focusNode: _cardFocus,
      includeSemantics: false,
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.contextMenu ||
            (event.logicalKey == LogicalKeyboardKey.f10 &&
                HardwareKeyboard.instance.isShiftPressed)) {
          final RenderBox box = context.findRenderObject()! as RenderBox;
          unawaited(_showMenu(box.localToGlobal(Offset(0, box.size.height))));
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          behavior: HitTestBehavior.deferToChild,
          onSecondaryTapUp: (details) =>
              unawaited(_showMenu(details.globalPosition)),
          child: Stack(
            children: <Widget>[
              widget.child,
              if (_hovering || _focused || _menuOpen)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Builder(
                    builder: (buttonContext) => AppIconButton(
                      tooltip: context.l10n.metadataMoreActions,
                      semanticLabel: context.l10n.metadataMoreActions,
                      icon: const Icon(Icons.more_vert),
                      variant: M3EIconButtonVariant.tonal,
                      size: M3EIconButtonSize.xs,
                      onPressed: () {
                        final RenderBox box =
                            buttonContext.findRenderObject()! as RenderBox;
                        unawaited(
                          _showMenu(
                            box.localToGlobal(Offset(0, box.size.height)),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMenu(Offset globalPosition) async {
    if (_menuOpen || !widget.enabled) {
      return;
    }
    final FocusNode? focused = FocusManager.instance.primaryFocus;
    final FocusNode restoreFocus =
        focused == _cardFocus || focused?.ancestors.contains(_cardFocus) == true
        ? focused!
        : _cardFocus;
    setState(() => _menuOpen = true);
    final AppLocalizations l10n = context.l10n;
    try {
      await showPointerContextMenu<void>(
        context: context,
        globalPosition: globalPosition,
        children: <M3EMenuNode>[
          M3EMenuEntry(
            label: l10n.comicDetailShowInExplorer,
            leading: const Icon(LucideIcons.folderOpen),
            onPressed: () => _openInExplorer(context, ref),
          ),
          M3EMenuEntry(
            label: l10n.comicDetailEditMetadata,
            leading: const Icon(LucideIcons.squarePen),
            onPressed: () => _editMetadata(context, ref),
          ),
        ],
      );
    } finally {
      if (mounted) {
        setState(() => _menuOpen = false);
        if (ModalRoute.of(context)?.isCurrent != false &&
            restoreFocus.context != null) {
          restoreFocus.requestFocus();
        }
      }
    }
  }

  Future<Series?> _loadSeries(WidgetRef ref) {
    return ref.read(seriesRepoProvider).findById(widget.seriesId);
  }

  Future<void> _openInExplorer(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = context.l10n;
    try {
      final Series? series = await _loadSeries(ref);
      if (series == null) {
        if (context.mounted) {
          showErrorSnackbar(
            context,
            AppException(l10n.comicDetailShowInExplorerFailed),
          );
        }
        return;
      }
      await ref.read(showInFileExplorerProvider)(series.folderPath);
    } on Object catch (error, stackTrace) {
      debugPrint(
        'showInFileExplorer failed for series "${widget.seriesId}": $error',
      );
      if (!context.mounted) {
        return;
      }
      final AppException failure = error is AppException
          ? error
          : AppException(
              l10n.comicDetailShowInExplorerFailed,
              cause: error,
              stackTrace: stackTrace,
            );
      showErrorSnackbar(context, failure);
    }
  }

  Future<void> _editMetadata(BuildContext context, WidgetRef ref) async {
    try {
      final Series? series = await _loadSeries(ref);
      if (!context.mounted) {
        return;
      }
      if (series == null) {
        showErrorSnackbar(
          context,
          AppException(context.l10n.seriesDetailNotFound(widget.name)),
        );
        return;
      }
      await showSeriesMetadataEdit(context: context, series: series);
    } on Object catch (error) {
      if (context.mounted) {
        showErrorSnackbar(context, error);
      }
    }
  }
}
