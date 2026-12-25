import 'package:flutter/material.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:eromi/shared/ui/l10n/library_display_target_l10n.dart';

/// Body-top catalog row: 漫画 / 系列 胶囊切换（与管理页同款 [ExpressiveSegmentedBar]）+ 当前数量（末端）。
///
/// Scrolls with the grid/list; the pinned header is title + actions only.
class LibraryCatalogToolbar extends StatelessWidget {
  const LibraryCatalogToolbar({
    super.key,
    required this.displayTarget,
    required this.comicCount,
    required this.seriesCount,
    required this.onDisplayTargetChanged,
  });

  final LibraryDisplayTarget displayTarget;
  final int? comicCount;
  final int? seriesCount;
  final ValueChanged<LibraryDisplayTarget> onDisplayTargetChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final M3ETypeScale type = theme.typeScale;

    final comics = displayTarget == LibraryDisplayTarget.comics;
    final count = comics ? comicCount : seriesCount;
    final String countLabel = count == null
        ? '—'
        : comics
        ? l10n.comicCount(count)
        : l10n.librarySeriesCount(count);

    final labels = [
      l10n.libraryDisplayTargetTabLabel(LibraryDisplayTarget.comics),
      l10n.libraryDisplayTargetTabLabel(LibraryDisplayTarget.series),
    ];
    final tabs = ExpressiveSegmentedBar(
      segments: [
        for (final label in labels) ExpressiveSegmentedSegment(label: label),
      ],
      selectedIndex: comics ? 0 : 1,
      onSelected: _handleSelected,
    );
    final countText = Text(
      countLabel,
      style: type.labelLarge.copyWith(
        color: scheme.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final scaler = MediaQuery.textScalerOf(context);
    double measure(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: type.labelLarge),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final rowWidth =
        labels.fold<double>(0, (width, label) => width + measure(label) + 28) +
        8 +
        12 +
        measure(countLabel);
    return TonalSurface(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < rowWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tabs,
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: countText,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: tabs),
              const SizedBox(width: 12),
              countText,
            ],
          );
        },
      ),
    );
  }

  void _handleSelected(int index) {
    onDisplayTargetChanged(
      index == 0 ? LibraryDisplayTarget.comics : LibraryDisplayTarget.series,
    );
  }
}
