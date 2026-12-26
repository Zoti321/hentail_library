import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_card_actions.dart';
import 'package:eromi/features/comic/presentation/actions/comic_catalog_selection_actions.dart';
import 'package:eromi/features/comic/public/ui/comic_cover_content.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_cover_renderer.dart';
import 'package:eromi/shared/ui/slots/series_slots.dart';

/// comic 侧的系列 UI 槽位默认实现（bootstrap 通过 shared/di token 注入）。
Widget buildSeriesCoverSlot(SeriesCoverSlotArgs args) {
  final String? comicId = args.fallbackComicId;
  if (comicId == null) {
    return const SizedBox.shrink();
  }
  return ComicCoverContent(
    comicId: comicId,
    priority: _priorityOf(args.priority),
    gridIndex: args.gridIndex,
    coverViewportScope: args.coverViewportScope,
    attachViewportSensor: args.attachViewportSensor,
    enableHero: args.enableHero,
    enableImageCopy: args.enableImageCopy,
    paintVariant: args.detail
        ? ComicCoverPaintVariant.detail
        : ComicCoverPaintVariant.card,
  );
}

Widget buildSeriesMemberCoverSlot(SeriesMemberCoverSlotArgs args) {
  return ComicCoverContent(
    comicId: args.comicId,
    gridIndex: args.gridIndex,
    coverViewportScope: args.coverViewportScope,
    // Grid↔detail hero is optional; disable so reorder drag proxy cannot
    // create a second Hero with the same tag over the opacity-0 source.
    enableHero: false,
  );
}

Widget buildSeriesMemberCardSlot(SeriesMemberCardArgs args, Widget child) {
  return ComicCardActions.fromBrowse(
    item: (
      comicId: args.comicId,
      title: args.title,
      pageCount: args.pageCount ?? 0,
      path: args.path,
      groupChipName: null,
      tagNames: const <String>[],
      searchSnippet: null,
    ),
    child: child,
  );
}

Future<void> runSeriesMemberSelectionActions(
  BuildContext context,
  WidgetRef ref,
  List<String> ids,
) {
  return openComicMetadataEditorForIds(
    context,
    ref,
    ids,
    exitSelectionOnDone: true,
  );
}

ThumbnailPriority _priorityOf(int index) {
  final List<ThumbnailPriority> values = ThumbnailPriority.values;
  return values[index.clamp(0, values.length - 1)];
}
