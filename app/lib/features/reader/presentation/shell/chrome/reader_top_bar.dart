import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/reader/presentation/layout/reader_chrome_metrics.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_chrome_band.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_chrome_scope.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Lab 顶栏：磨砂 tonal surface + 静态 toolbar（漫画名/系列名双行）。
///
/// 不用 [M3EAppBar.top]：其 docked 实现会订阅 Scaffold 的
/// [ScrollNotificationObserver]，在条漫视口布局阶段同步 [State.setState]。
class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.onOpenSettings,
    this.onToggleFullscreen,
    this.onOpenSeriesCatalog,
    this.isFullscreen = false,
    this.moreMenuEntries = const <M3EMenuNode>[],
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onOpenSeriesCatalog;
  final bool isFullscreen;
  final List<M3EMenuNode> moreMenuEntries;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final tokens =
        Theme.of(context).extension<AppThemeTokens>() ?? AppThemeTokens.shared;
    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final bool compactChrome = WindowSizeClass.fromWidth(viewportWidth)
        .isCompact;
    final type = M3ETheme.of(context).typeScale;
    final scaler = MediaQuery.textScalerOf(context);
    final double titleHeight =
        scaler.scale(type.titleSmall.fontSize ?? 14) *
        (type.titleSmall.height ?? 1.4);
    final double subtitleHeight = subtitle == null
        ? 0
        : scaler.scale(type.labelMedium.fontSize ?? 12) *
              (type.labelMedium.height ?? 1.4);
    final double toolbarHeight = math.max(
      ReaderChromeMetrics.topBarMinHeight,
      titleHeight + subtitleHeight + tokens.spacing.sm * 2,
    );
    final EdgeInsets horizontalInsets = EdgeInsets.symmetric(
      horizontal: ReaderChromeMetrics.chromeContentHorizontalPadding(
        viewportWidth,
      ),
    );

    final List<M3EMenuNode> menuEntries = <M3EMenuNode>[
      if (compactChrome && onOpenSeriesCatalog != null)
        M3EMenuEntry(
          label: l10n.readerSeriesCatalog,
          onPressed: onOpenSeriesCatalog,
        ),
      ...moreMenuEntries,
    ];

    final List<Widget> actions = <Widget>[
      if (!compactChrome && onToggleFullscreen != null)
        _ReaderTopBarIconButton(
          icon: isFullscreen ? Symbols.fullscreen_exit : Symbols.fullscreen,
          tooltip: isFullscreen
              ? l10n.readerExitFullscreen
              : l10n.readerEnterFullscreen,
          semanticLabel: isFullscreen
              ? l10n.readerExitFullscreenSemantic
              : l10n.readerEnterFullscreenSemantic,
          onPressed: onToggleFullscreen,
        ),
      if (!compactChrome && onOpenSeriesCatalog != null)
        _ReaderTopBarIconButton(
          icon: Symbols.list,
          tooltip: l10n.readerSeriesCatalog,
          semanticLabel: l10n.readerSeriesCatalog,
          onPressed: onOpenSeriesCatalog,
        ),
      _ReaderTopBarIconButton(
        icon: Symbols.settings,
        tooltip: l10n.readerSettingsTitle,
        semanticLabel: l10n.readerSettingsTitle,
        onPressed: onOpenSettings,
      ),
      if (menuEntries.isEmpty)
        _ReaderTopBarIconButton(
          icon: Symbols.more_vert,
          tooltip: l10n.metadataMoreActions,
          semanticLabel: l10n.metadataMoreActions,
          onPressed: null,
        )
      else
        AnchoredMenu(
          position: M3EMenuAnchorPosition.bottomEnd,
          children: menuEntries,
          anchorBuilder: (BuildContext context, VoidCallback open) {
            return _ReaderTopBarIconButton(
              icon: Symbols.more_vert,
              tooltip: l10n.metadataMoreActions,
              semanticLabel: l10n.metadataMoreActions,
              onPressed: open,
            );
          },
        ),
    ];

    return ReaderChromeBand(
      edge: ReaderChromeBandEdge.top,
      padding: horizontalInsets,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: toolbarHeight,
          child: NavigationToolbar(
            centerMiddle: false,
            leading: _ReaderTopBarIconButton(
              icon: Symbols.arrow_back,
              tooltip: l10n.shellBack,
              semanticLabel: l10n.readerBackSemantic,
              onPressed: onBack,
            ),
            middle: _ReaderAppBarTitleBlock(title: title, subtitle: subtitle),
            trailing: DecoratedBox(
              decoration: BoxDecoration(
                color: M3ETheme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(tokens.radius.pill),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderTopBarIconButton extends StatelessWidget {
  const _ReaderTopBarIconButton({
    required this.icon,
    required this.tooltip,
    required this.semanticLabel,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final double iconSize = ReaderChromeMetrics.actionIconSizeOf(
      MediaQuery.sizeOf(context).width,
    );
    return AppIconButton(
      icon: Icon(icon, size: iconSize),
      variant: M3EIconButtonVariant.standard,
      size: M3EIconButtonSize.sm,
      tooltip: tooltip,
      semanticLabel: semanticLabel,
      onPressed: onPressed,
    );
  }
}

class _ReaderAppBarTitleBlock extends StatelessWidget {
  const _ReaderAppBarTitleBlock({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final ReaderChromeScope scope = ReaderChromeScope.of(context);
    final M3ETypeScale type = M3ETheme.of(context).typeScale;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AppTooltip(
          message: title,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type.titleSmall.copyWith(color: scope.onChrome),
          ),
        ),
        if (subtitle != null)
          AppTooltip(
            message: subtitle!,
            child: Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type.labelMedium.copyWith(color: scope.onChromeVariant),
            ),
          ),
      ],
    );
  }
}
