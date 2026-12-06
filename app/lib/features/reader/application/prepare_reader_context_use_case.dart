import 'package:hentai_library/shared/application/contracts/comic_read_query.dart';
import 'package:hentai_library/shared/application/contracts/find_series_reading_context_query.dart';

typedef PreparedReaderItem = ({String comicId, String title, int order});
typedef PreparedReaderContext = ({
  String? seriesId,
  List<PreparedReaderItem> items,

  /// One-shot post-open jump (1-based). Not a history mirror — open uses
  /// `OpenedReadSession.resumePageIndex`.
  int? pendingJumpPageOneBased,
});

/// 准备一次阅读入口的系列顺序、展示标题与一次性跳页 token。
class PrepareReaderContextUseCase {
  const PrepareReaderContextUseCase({
    required this.seriesContext,
    required this.comics,
  });
  final FindSeriesReadingContextQuery seriesContext;
  final ComicReadQuery comics;

  Future<PreparedReaderContext> call({
    required String comicId,
    bool incognito = false,
    bool startFromFirstPage = false,
    int? pendingJumpPageOneBased,
  }) async {
    final id = comicId.trim();
    final context = await seriesContext(id);
    // Open path owns resume; this token is only for an explicit extra jump.
    final int? jump = (incognito || startFromFirstPage)
        ? null
        : pendingJumpPageOneBased;
    if (context == null) {
      return (
        seriesId: null,
        items: [
          (comicId: id, title: await comics.displayTitleById(id), order: 0),
        ],
        pendingJumpPageOneBased: jump,
      );
    }
    final ids = context.orderedComicIds;
    final titles = await comics.displayTitlesByIds(ids);
    return (
      seriesId: context.seriesId,
      items: [
        for (var i = 0; i < ids.length; i++)
          (comicId: ids[i], title: titles[ids[i]]!, order: i),
      ],
      pendingJumpPageOneBased: jump,
    );
  }
}
