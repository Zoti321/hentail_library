import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';

import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_sort_section.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/series/public.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';

/// 库页筛选排序抽屉中的「分组」区（MD3E 生产实现）。
///
/// 漫画 Tab：不分组 / 按系列分组（单选）；系列 Tab：不分组 / 按连载状态分组（单选）。
class LibraryGroupingSection extends ConsumerWidget {
  const LibraryGroupingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LibraryDisplayTarget displayTarget = ref.watch(
      libraryDisplayTargetProvider,
    );
    return switch (displayTarget) {
      LibraryDisplayTarget.comics => const _ComicsGroupingSection(),
      LibraryDisplayTarget.series => const _SeriesGroupingSection(),
    };
  }
}

class _ComicsGroupingSection extends ConsumerWidget {
  const _ComicsGroupingSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LibraryComicGrouping selected = ref.watch(
      activeLibraryComicFiltersProvider.select(
        (AsyncValue<LibraryComicBrowsePreferences> state) =>
            state.value?.grouping ?? LibraryComicGrouping.defaultValue,
      ),
    );
    final notifier = ref.watch(activeLibraryComicFiltersNotifierProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _GroupingRadioRow(
          label: context.l10n.libraryGroupNone,
          selected: selected == LibraryComicGrouping.none,
          onSelected: () => notifier.setGrouping(LibraryComicGrouping.none),
        ),
        _GroupingRadioRow(
          label: context.l10n.libraryGroupBySeries,
          selected: selected == LibraryComicGrouping.bySeries,
          onSelected: () => notifier.setGrouping(LibraryComicGrouping.bySeries),
        ),
      ],
    );
  }
}

class _SeriesGroupingSection extends ConsumerWidget {
  const _SeriesGroupingSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LibrarySeriesGrouping selected = ref.watch(
      librarySeriesTabGroupingProvider,
    );
    final notifier = ref.watch(activeLibrarySeriesFiltersNotifierProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _GroupingRadioRow(
          label: context.l10n.libraryGroupNone,
          selected: selected == LibrarySeriesGrouping.none,
          onSelected: () => notifier.setGrouping(LibrarySeriesGrouping.none),
        ),
        _GroupingRadioRow(
          label: context.l10n.libraryGroupBySerializationStatus,
          selected: selected == LibrarySeriesGrouping.bySerializationStatus,
          onSelected: () =>
              notifier.setGrouping(LibrarySeriesGrouping.bySerializationStatus),
        ),
      ],
    );
  }
}

class _GroupingRadioRow extends StatelessWidget {
  const _GroupingRadioRow({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return InkWell(
      onTap: onSelected,
      overlayColor: m3eStateLayerOverlay(cs.onSurface),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: kLibrarySortSectionInset,
          vertical: 8,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 24,
              height: 24,
              child: RadioGroup<bool>(
                groupValue: selected,
                onChanged: (_) => onSelected(),
                child: Radio<bool>(value: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
