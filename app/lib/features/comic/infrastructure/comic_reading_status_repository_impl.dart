import 'package:eromi/features/comic/domain/comic_reading_status.dart';
import 'package:eromi/infrastructure/frb/frb_call_guard.dart';
import 'package:eromi/src/rust/api/comic_reading_status.dart' as rust;

rust.ComicReadingStatusDto mapComicReadingStatus(ComicReadingStatus status) =>
    switch (status) {
      ComicReadingStatus.wantToRead => rust.ComicReadingStatusDto.wantToRead,
      ComicReadingStatus.reading => rust.ComicReadingStatusDto.reading,
      ComicReadingStatus.read => rust.ComicReadingStatusDto.read,
      ComicReadingStatus.onHold => rust.ComicReadingStatusDto.onHold,
      ComicReadingStatus.dropped => rust.ComicReadingStatusDto.dropped,
    };

class ComicReadingStatusRepositoryImpl implements ComicReadingStatusRepository {
  const ComicReadingStatusRepositoryImpl();

  @override
  Future<ComicReadingStatus?> getStatus(String comicId) => guardFrb(() async {
    final status = await rust.getComicReadingStatusFrb(comicId: comicId);
    return switch (status) {
      null => null,
      rust.ComicReadingStatusDto.wantToRead => ComicReadingStatus.wantToRead,
      rust.ComicReadingStatusDto.reading => ComicReadingStatus.reading,
      rust.ComicReadingStatusDto.read => ComicReadingStatus.read,
      rust.ComicReadingStatusDto.onHold => ComicReadingStatus.onHold,
      rust.ComicReadingStatusDto.dropped => ComicReadingStatus.dropped,
    };
  }, fallbackMessage: '读取阅读状态失败');

  @override
  Future<void> setStatus(String comicId, ComicReadingStatus? status) =>
      guardFrb(
        () => rust.setComicReadingStatusFrb(
          comicId: comicId,
          status: status == null ? null : mapComicReadingStatus(status),
        ),
        fallbackMessage: '保存阅读状态失败',
      );
}
