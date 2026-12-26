import 'dart:async';

import 'package:eromi/features/comic/presentation/providers/comic_metadata_use_case_providers.dart';
import 'package:eromi/shared/application/logging/app_log.dart';
import 'package:eromi/features/comic/presentation/patterns/metadata_edit/comic_metadata_edit_draft.dart';
import 'package:eromi/features/comic/presentation/view_models/comic_metadata_edit_ui_state.dart';
import 'package:eromi/features/comic/presentation/view_models/comic_metadata_editor_notifier.dart';
import 'package:eromi/features/comic/presentation/mappers/comic_metadata_edit_mappers.dart';
import 'package:eromi/features/comic/domain/comic.dart';
import 'package:eromi/features/comic/domain/value_objects/comic_metadata_form.dart';
import 'package:eromi/shared/domain/models/value_objects/series_item_membership.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'comic_metadata_edit_session_notifier.g.dart';

/// 漫画元数据编辑会话：持有草稿 / 锁 / 校验 / 保存中状态。
///
/// 持久化命令仍委托 [ComicMetadataEditorNotifier]。
@Riverpod()
class ComicMetadataEditSession extends _$ComicMetadataEditSession {
  late Comic _original;

  @override
  ComicMetadataEditUiState build(Comic comic) {
    _original = comic;
    unawaited(Future<void>.microtask(_loadSeriesSortMembership));
    return ComicMetadataEditUiState(
      draft: comicMetadataDraftFromComic(comic),
      locks: comic.locks,
      comicId: comic.comicId,
      resourcePath: comic.path,
    );
  }

  void updateDraft(ComicMetadataEditDraft draft) {
    state = state.copyWith(
      draft: draft,
      clearTitleError:
          state.titleError != null && draft.validateTitle() == null,
    );
  }

  Future<void> setLock({
    bool? title,
    bool? description,
    bool? publishedAt,
    bool? contentRating,
    bool? authors,
    bool? tags,
    bool? languages,
    bool? parodies,
    bool? characters,
  }) async {
    if (state.saving) {
      return;
    }
    await ref
        .read(comicMetadataEditorProvider.notifier)
        .setLocks(
          _original.comicId,
          title: title,
          description: description,
          publishedAt: publishedAt,
          contentRating: contentRating,
          authors: authors,
          tags: tags,
          languages: languages,
          parodies: parodies,
          characters: characters,
        );
    if (ref.mounted) {
      state = state.copyWith(
        locks: state.locks.copyWith(
          title: title,
          description: description,
          publishedAt: publishedAt,
          contentRating: contentRating,
          authors: authors,
          tags: tags,
          languages: languages,
          parodies: parodies,
          characters: characters,
        ),
      );
    }
  }

  /// 校验并保存。
  Future<ComicMetadataEditSaveResult> save({
    Future<void> Function()? saveCatalogs,
  }) async {
    if (state.saving) {
      return ComicMetadataEditSaveResult.busy;
    }
    final String? titleError = state.draft.validateTitle();
    if (titleError != null) {
      state = state.copyWith(titleError: titleError);
      return ComicMetadataEditSaveResult.titleInvalid;
    }

    final SeriesItemMembership? seed = state.seed;
    final String? sortText = state.draft.seriesSortOrderText;
    double? sortOrder;
    if (seed != null && sortText != null) {
      final String trimmed = sortText.trim();
      final double? parsed = double.tryParse(trimmed);
      if (trimmed.isEmpty || parsed == null || !parsed.isFinite) {
        return ComicMetadataEditSaveResult.seriesSortInvalid;
      }
      sortOrder = parsed;
    }

    state = state.copyWith(saving: true);
    try {
      await saveCatalogs?.call();
      if (!ref.mounted) return ComicMetadataEditSaveResult.busy;
      await ref.read(saveComicMetadataUseCaseProvider)(
        comicMetadataFormFromDraft(state.draft, _original).normalized,
        _original,
        sort: seed != null && sortOrder != null
            ? (
                seed: seed,
                sortOrder: sortOrder,
                draftLocked: seed.sortOrderLocked,
              )
            : null,
      );
      return ComicMetadataEditSaveResult.succeeded;
    } finally {
      if (ref.mounted) {
        state = state.copyWith(saving: false);
      }
    }
  }

  Future<void> _loadSeriesSortMembership() async {
    try {
      final SeriesItemMembership? membership = await ref
          .read(comicMetadataEditorProvider.notifier)
          .findSeriesMembership(_original.comicId);
      if (!ref.mounted) {
        return;
      }
      if (membership == null) {
        return;
      }
      state = state.copyWith(
        seed: membership,
        draft: state.draft.copyWith(
          seriesSortOrderText: _formatSortOrder(membership.sortOrder),
        ),
      );
    } catch (error, stackTrace) {
      logError(AppLog.ui('editMetadata'), '加载系列排序成员失败（可忽略）', error, stackTrace);
    }
  }
}

String _formatSortOrder(double value) {
  if (value == value.roundToDouble()) {
    return value.round().toString();
  }
  return value.toString();
}
