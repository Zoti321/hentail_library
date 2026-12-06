import 'package:hentai_library/shared/presentation/providers/comic_read_query_provider.dart';
import 'package:hentai_library/features/reader/application/prepare_reader_context_use_case.dart';
import 'package:hentai_library/features/reader/presentation/routing/reader_route_context.dart';
import 'package:hentai_library/shared/presentation/providers/series_reading_context_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'series_reader_provider.g.dart';

class ReadSessionContextData {
  const ReadSessionContextData({
    required this.seriesId,
    required this.navContext,
    required this.pendingJumpPageOneBased,
  });

  final String? seriesId;
  final ReaderNavContextData navContext;

  /// One-shot post-open jump (1-based). Open uses resumePageIndex; Shell
  /// consumes this once via [takePendingPageJump].
  final int? pendingJumpPageOneBased;

  bool get hasSeriesContext => seriesId != null && seriesId!.isNotEmpty;
}

ReadSessionContextData emptyReadSessionContextData(String sessionKey) {
  return ReadSessionContextData(
    seriesId: null,
    navContext: buildReaderNavContextData(
      items: const <ReaderComicListItem>[],
      currentComicId: sessionKey,
      pendingJumpPageOneBased: null,
    ),
    pendingJumpPageOneBased: null,
  );
}

@riverpod
Future<ReadSessionContextData> readSessionContextForReader(
  Ref ref, {
  required String comicId,
  bool incognito = false,
  bool startFromFirstPage = false,
  bool seriesNavigation = true,
}) async {
  if (!seriesNavigation) {
    return emptyReadSessionContextData(comicId);
  }
  // Open owns resume via OpenedReadSession; no history mirror jump token here.
  // Explicit post-open jumps can pass pendingJumpPageOneBased into the use case
  // from a dedicated intent path when needed.
  final prepared =
      await PrepareReaderContextUseCase(
        seriesContext: ref.read(findSeriesReadingContextQueryProvider),
        comics: ref.read(comicReadQueryProvider),
      )(
        comicId: comicId,
        incognito: incognito,
        startFromFirstPage: startFromFirstPage,
      );
  return ReadSessionContextData(
    seriesId: prepared.seriesId,
    navContext: buildReaderNavContextData(
      items: [
        for (final item in prepared.items)
          ReaderComicListItem(
            comicId: item.comicId,
            title: item.title,
            order: item.order,
          ),
      ],
      currentComicId: comicId.trim(),
      pendingJumpPageOneBased: prepared.pendingJumpPageOneBased,
    ),
    pendingJumpPageOneBased: prepared.pendingJumpPageOneBased,
  );
}
