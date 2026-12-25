import 'package:eromi/design-system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/features/reader/domain/auto_play_interval.dart';
import 'package:eromi/features/reader/presentation/layout/reader_chrome_metrics.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_chrome_band.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_page_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Lab 阅读器底栏：tonal 面板上的进度 · 翻页 · 自动播放。
class ReaderBottomBar extends StatelessWidget {
  const ReaderBottomBar({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
    required this.onPreviousPage,
    required this.onNextPage,
    this.autoScroll = false,
    this.autoPlayEnabled = false,
    this.autoPlayIntervalSeconds = kReaderAutoPlayIntervalDefault,
    this.onAutoPlayChanged,
  });

  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;
  final VoidCallback? onPreviousPage;
  final VoidCallback? onNextPage;
  final bool autoScroll;
  final bool autoPlayEnabled;
  final int autoPlayIntervalSeconds;
  final ValueChanged<bool>? onAutoPlayChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final tokens =
        Theme.of(context).extension<AppThemeTokens>() ?? AppThemeTokens.shared;
    final String playbackLabel = autoScroll
        ? (autoPlayEnabled
              ? l10n.readerPauseAutoScroll
              : l10n.readerStartAutoScroll)
        : l10n.readerSettingsAutoPlay;
    final MediaQueryData media = MediaQuery.of(context);
    final double width = media.size.width;
    final bool canPrev = currentPage > 1;
    final bool canNext = totalPages > 0 && currentPage < totalPages;
    final EdgeInsets padding = EdgeInsets.fromLTRB(
      ReaderChromeMetrics.chromeContentHorizontalPadding(width),
      ReaderChromeMetrics.bottomBarTopPaddingOf(width),
      ReaderChromeMetrics.chromeContentHorizontalPadding(width),
      media.padding.bottom + ReaderChromeMetrics.edgeGapOf(width),
    );

    return ReaderChromeBand(
      edge: ReaderChromeBandEdge.bottom,
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: ReaderChromeMetrics.bottomBarMinHeightOf(width),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ReaderPageProgress(
              currentPage: currentPage,
              totalPages: totalPages,
              onPageChanged: onPageChanged,
              autoPlayEnabled: autoPlayEnabled && !autoScroll,
              autoPlayIntervalSeconds: autoPlayIntervalSeconds,
            ),
            SizedBox(height: ReaderChromeMetrics.progressControlsGapOf(width)),
            DecoratedBox(
              decoration: BoxDecoration(
                color: M3ETheme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(tokens.radius.lg),
              ),
              child: Row(
                children: <Widget>[
                  _ReaderIconButton(
                    icon: Symbols.chevron_left,
                    tooltip: l10n.readerPrevPage,
                    semanticLabel: l10n.readerPrevPage,
                    onPressed: canPrev ? onPreviousPage : null,
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.center,
                      child: onAutoPlayChanged != null
                          ? _ReaderIconButton(
                              icon: autoPlayEnabled
                                  ? Symbols.pause
                                  : Symbols.play_arrow,
                              tooltip: playbackLabel,
                              semanticLabel: playbackLabel,
                              onPressed: () =>
                                  onAutoPlayChanged!(!autoPlayEnabled),
                              filled: autoPlayEnabled,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  _ReaderIconButton(
                    icon: Symbols.chevron_right,
                    tooltip: l10n.readerNextPage,
                    semanticLabel: l10n.readerNextPage,
                    onPressed: canNext ? onNextPage : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderIconButton extends StatelessWidget {
  const _ReaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.semanticLabel,
    this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final double iconSize = ReaderChromeMetrics.actionIconSizeOf(
      MediaQuery.sizeOf(context).width,
    );
    return AppIconButton(
      icon: Icon(icon, size: iconSize),
      variant: filled
          ? M3EIconButtonVariant.tonal
          : M3EIconButtonVariant.standard,
      size: M3EIconButtonSize.sm,
      tooltip: tooltip,
      semanticLabel: semanticLabel,
      onPressed: onPressed,
    );
  }
}
