import 'package:eromi/features/comic/domain/comic_reading_status.dart';
import 'package:eromi/l10n/app_localizations.dart';

extension ComicReadingStatusL10n on AppLocalizations {
  String comicReadingStatusLabel(ComicReadingStatus status) => switch (status) {
    ComicReadingStatus.wantToRead => comicReadingStatusWantToRead,
    ComicReadingStatus.reading => comicReadingStatusReading,
    ComicReadingStatus.read => comicReadingStatusRead,
    ComicReadingStatus.onHold => comicReadingStatusOnHold,
    ComicReadingStatus.dropped => comicReadingStatusDropped,
  };
}
