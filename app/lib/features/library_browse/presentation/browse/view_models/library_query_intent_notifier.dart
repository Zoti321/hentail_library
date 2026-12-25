import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/core/util/debouncer.dart';
import 'package:eromi/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/normalize_browse_keyword.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'library_query_intent_notifier.g.dart';

/// Intent 控制层：仅处理页面交互命令，负责更新查询意图状态。
/// 不直接读取漫画/系列数据，也不承担展示列表的派生逻辑。
@Riverpod(keepAlive: true)
class LibraryQueryIntentNotifier extends _$LibraryQueryIntentNotifier {
  final _inactiveKeywords = <String, ({String comics, String series})>{};
  static const _filterDebounceDuration = Duration(milliseconds: 300);
  late final Debouncer _filterQueryDebouncer = Debouncer(
    duration: _filterDebounceDuration,
  );

  @override
  LibraryQueryIntent build() {
    ref.onDispose(() {
      _inactiveKeywords.clear();
      _filterQueryDebouncer.dispose();
    });
    ref.listen(browseLibraryIdProvider, (_, next) {
      final current = state;
      if (current.libraryId == next) return;
      _filterQueryDebouncer.cancel();
      final id = current.libraryId;
      if (id != null &&
          (current.comicKeyword.isNotEmpty ||
              current.seriesKeyword.isNotEmpty)) {
        _inactiveKeywords[id] = (
          comics: current.comicKeyword,
          series: current.seriesKeyword,
        );
      }
      final restored = _inactiveKeywords.remove(next);
      state = LibraryQueryIntent(
        libraryId: next,
        comicKeyword: restored?.comics ?? '',
        seriesKeyword: restored?.series ?? '',
        displayTarget: current.displayTarget,
      );
    });
    ref.listen<LibraryDisplayTarget>(
      libraryBrowseShellPreferencesProvider.select(
        (AsyncValue<LibraryBrowseShellPreferences> async) =>
            async.asData?.value.defaultLibraryDisplayTarget ??
            LibraryBrowseShellPreferences.defaultDisplayTarget,
      ),
      (LibraryDisplayTarget? previous, LibraryDisplayTarget next) {
        if (previous == next) {
          return;
        }
        state = state.copyWith(displayTarget: next);
      },
    );
    return LibraryQueryIntent(
      libraryId: ref.read(browseLibraryIdProvider),
      displayTarget: _defaultLibraryDisplayTarget(),
    );
  }

  void forgetLibrary(String libraryId) {
    _inactiveKeywords.remove(libraryId);
    if (state.libraryId != libraryId) return;
    _filterQueryDebouncer.cancel();
    state = state.copyWith(comicKeyword: '', seriesKeyword: '');
  }

  LibraryDisplayTarget _defaultLibraryDisplayTarget() {
    return ref
            .read(libraryBrowseShellPreferencesProvider)
            .asData
            ?.value
            .defaultLibraryDisplayTarget ??
        LibraryBrowseShellPreferences.defaultDisplayTarget;
  }

  /// 写入当前 Tab 的关键词（先 [normalizeBrowseKeyword]）。
  ///
  /// [debounce] 为 true 时连续调用只保留最后一次（300ms）；回车提交传 false。
  void setFilterQuery(String? query, {bool debounce = true}) {
    final LibraryDisplayTarget target = state.displayTarget;
    final String next = normalizeBrowseKeyword(query);
    void apply() {
      state = switch (target) {
        LibraryDisplayTarget.comics => state.copyWith(comicKeyword: next),
        LibraryDisplayTarget.series => state.copyWith(seriesKeyword: next),
      };
    }

    if (!debounce) {
      _filterQueryDebouncer.cancel();
      apply();
      return;
    }
    _filterQueryDebouncer.run(apply);
  }

  /// 立即提交当前 Tab 关键词（取消挂起的防抖写入）。
  void commitKeyword(String? query) {
    setFilterQuery(query, debounce: false);
  }

  void setDisplayTarget(LibraryDisplayTarget target) {
    state = state.copyWith(displayTarget: target);
  }

  /// 立即清空当前 Tab 的关键词。
  void clearKeyword() {
    _filterQueryDebouncer.cancel();
    state = switch (state.displayTarget) {
      LibraryDisplayTarget.comics => state.copyWith(comicKeyword: ''),
      LibraryDisplayTarget.series => state.copyWith(seriesKeyword: ''),
    };
  }

  void resetFilter() {
    _filterQueryDebouncer.cancel();
    state = state.copyWith(
      comicKeyword: '',
      seriesKeyword: '',
      displayTarget: _defaultLibraryDisplayTarget(),
    );
  }
}
