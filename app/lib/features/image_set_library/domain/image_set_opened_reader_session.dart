import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';

/// Image set / Artwork Read session with display title resolved (ADR-0079 § reading scope).
class ImageSetOpenedReaderSession {
  const ImageSetOpenedReaderSession({
    required this.libraryId,
    required this.imageSetId,
    required this.title,
    required this.pages,
    required this.startIndex,
  });

  final String libraryId;
  final String imageSetId;
  final String title;
  final List<ImageSetImage> pages;
  final int startIndex;
}
