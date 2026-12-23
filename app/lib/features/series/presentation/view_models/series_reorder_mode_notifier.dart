import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';

class SeriesReorderModeState {
  const SeriesReorderModeState({this.seriesId});

  final String? seriesId;

  bool get active => seriesId != null;

  bool isActiveFor(String id) => seriesId == id;
}

/// 系列详情页内拖拽重排模式（与 catalog 多选互斥）。
class SeriesReorderModeNotifier extends Notifier<SeriesReorderModeState> {
  @override
  SeriesReorderModeState build() {
    ref.listen<CatalogSelectionState>(catalogSelectionProvider, (
      CatalogSelectionState? previous,
      CatalogSelectionState next,
    ) {
      if (next.isSeriesDetailSelection && state.active) {
        state = const SeriesReorderModeState();
      }
    });
    return const SeriesReorderModeState();
  }

  void enter(String seriesId) {
    final String id = seriesId.trim();
    if (id.isEmpty) {
      return;
    }
    ref.read(catalogSelectionProvider.notifier).exit();
    state = SeriesReorderModeState(seriesId: id);
  }

  void exitAfterLeaving(String id) {
    if (!ref.mounted || !state.isActiveFor(id)) return;
    final leaving = state;
    scheduleMicrotask(() {
      if (ref.mounted && identical(state, leaving)) exit();
    });
  }

  void exit() {
    if (!state.active) {
      return;
    }
    state = const SeriesReorderModeState();
  }
}

final seriesReorderModeProvider =
    NotifierProvider<SeriesReorderModeNotifier, SeriesReorderModeState>(
      SeriesReorderModeNotifier.new,
    );
