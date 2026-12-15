import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/shared/ui/l10n/library_display_target_l10n.dart';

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

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: ExpressiveSegmentedBar(
            segments: <ExpressiveSegmentedSegment>[
              ExpressiveSegmentedSegment(
                label: l10n.libraryDisplayTargetTabLabel(
                  LibraryDisplayTarget.comics,
                ),
              ),
              ExpressiveSegmentedSegment(
                label: l10n.libraryDisplayTargetTabLabel(
                  LibraryDisplayTarget.series,
                ),
              ),
            ],
            selectedIndex: displayTarget == LibraryDisplayTarget.comics ? 0 : 1,
            onSelected: _handleSelected,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          countLabel,
          style: type.labelLarge.copyWith(
            color: scheme.onSurfaceVariant,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  void _handleSelected(int index) {
    onDisplayTargetChanged(
      index == 0 ? LibraryDisplayTarget.comics : LibraryDisplayTarget.series,
    );
  }
}
