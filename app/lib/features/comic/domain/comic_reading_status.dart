/// A reader's explicit personal intent. Absence is not a sixth status.
enum ComicReadingStatus { wantToRead, reading, read, onHold, dropped }

abstract interface class ComicReadingStatusRepository {
  Future<ComicReadingStatus?> getStatus(String comicId);
  Future<void> setStatus(String comicId, ComicReadingStatus? status);
}
