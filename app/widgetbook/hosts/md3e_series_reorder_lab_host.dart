import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/features/series/domain/series_page_reorder.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_layout.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/presentation/providers/library_reorder_providers.dart';
import 'package:hentai_library/shared/presentation/providers/series_slot_providers.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

enum SeriesReorderScenario {
  slow('Reorder · slow save'),
  writeError('Reorder · save failure'),
  readError('Reorder · reload failure');

  const SeriesReorderScenario(this.label);
  final String label;
}

class SeriesReorderLabHost extends StatefulWidget {
  const SeriesReorderLabHost({super.key, required this.scenario});
  final SeriesReorderScenario scenario;
  @override
  State<SeriesReorderLabHost> createState() => _SeriesReorderLabHostState();
}

class _SeriesReorderLabHostState extends State<SeriesReorderLabHost> {
  bool saving = false;
  bool refreshFailed = false;
  List<SeriesDetailComicItem> items = List.generate(20, (index) {
    final volume = index + 1;
    final title = '第 $volume 卷 · 星海旅人穿过漫长冬夜之后的第一封来信';
    return SeriesDetailComicItem(
      title: title,
      pageCount: 112,
      readProgress: index / 20,
      comic: Comic.restore(
        comicId: '$volume',
        title: title,
        path: '/lab/$volume.zip',
        resourceType: ResourceType.zip,
        resourceSize: 1,
        pageCount: 112,
        createdAt: DateTime.utc(2026),
        lastUpdatedAt: DateTime.utc(2026),
      ),
    );
  });

  Future<void> _move(int from, int to) async {
    final previous = items;
    final moved = reorderSeriesPage(items, from, to);
    if (saving || moved == null || identical(previous, moved)) return;
    setState(() {
      items = moved;
      saving = true;
    });
    await Future<void>.delayed(
      Duration(seconds: widget.scenario == SeriesReorderScenario.slow ? 5 : 1),
    );
    if (!mounted) return;
    setState(() {
      saving = false;
      if (widget.scenario == SeriesReorderScenario.writeError) items = previous;
      refreshFailed = widget.scenario == SeriesReorderScenario.readError;
    });
    if (!refreshFailed) {
      showAppSnackbar(
        context,
        message: identical(items, previous)
            ? context.l10n.seriesReorderPersistFailed
            : context.l10n.seriesReorderSaved(to > from ? to : to + 1),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    return ProviderScope(
      overrides: [
        libraryReorderActiveStateProvider.overrideWithValue(false),
        exitLibraryReorderCommandProvider.overrideWithValue(() {}),
        seriesMemberCardSlotProvider.overrideWithValue((_, child) => child),
        seriesMemberCoverSlotProvider.overrideWithValue(
          (args) => ColoredBox(
            color: theme.colorScheme.secondaryContainer,
            child: Center(
              child: Text(
                args.comicId,
                style: theme.typeScale.displaySmall.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
        ),
      ],
      child: SeriesDetailLayout(
        seriesId: 'lab',
        page: 1,
        pageSize: 20,
        totalPages: 1,
        entry: SeriesDetailViewObject(
          title: '星海旅人',
          volumeCurrent: items.length,
          comics: items,
          showMetadataBlock: false,
        ),
        moreMenuEntries: const [],
        onPageChanged: (_) {},
        onReorder: _move,
        saving: saving,
        error: refreshFailed ? context.l10n.seriesReorderRefreshFailed : null,
        onRetry: () => setState(() => refreshFailed = false),
      ),
    );
  }
}
