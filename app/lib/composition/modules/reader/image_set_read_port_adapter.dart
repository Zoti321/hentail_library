import 'dart:typed_data';

import 'package:hentai_library/features/image_set_library/application/open_image_set_read_session_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_opened_reader_session.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_repository.dart';
import 'package:hentai_library/features/reader/domain/image_set_navigation.dart';
import 'package:hentai_library/features/reader/domain/image_set_read_port.dart';

/// composition：把 image_set_library Read session 接到 Reader [ImageSetReadPort]。
class ImageSetReadPortAdapter implements ImageSetReadPort {
  const ImageSetReadPortAdapter(this._openSession, this._repository);

  final OpenImageSetReadSessionUseCase _openSession;
  final ImageSetRepository _repository;

  @override
  Future<ImageSetOpenedReadSession> openSession({
    required String libraryId,
    required String imageSetId,
    required int startIndex,
    String? artworkId,
  }) async {
    final ImageSetOpenedReaderSession session = await _openSession(
      libraryId: libraryId,
      imageSetId: imageSetId,
      startIndex: startIndex,
      artworkId: artworkId,
    );
    return ImageSetOpenedReadSession(
      libraryId: session.libraryId,
      imageSetId: session.imageSetId,
      title: session.title,
      pages: <ImageSetReadPage>[
        for (int i = 0; i < session.pages.length; i++)
          _toReadPage(session.pages[i], i),
      ],
      startIndex: session.startIndex,
    );
  }

  @override
  Future<Uint8List> loadPageBytes(ImageSetReadPage page) {
    return _repository.loadPageBytes(page.libraryId, _toDomainImage(page));
  }

  @override
  Future<List<ImageSetNavItem>> listNavigableImageSets({
    required String libraryId,
  }) async => <ImageSetNavItem>[
    for (final ImageSet set in await _repository.listNonEmptyImageSets(
      libraryId,
    ))
      ImageSetNavItem(imageSetId: set.imageSetId, title: set.name),
  ];

  static ImageSetReadPage _toReadPage(ImageSetImage image, int index) {
    return ImageSetReadPage(
      imageSetImageId: image.imageSetImageId,
      imageSetId: image.imageSetId,
      libraryId: image.libraryId,
      carrierRelativePath: image.carrierRelativePath,
      memberPath: image.memberPath,
      carrierKind: image.carrierKind,
      name: image.name,
      index: index,
    );
  }

  static ImageSetImage _toDomainImage(ImageSetReadPage page) {
    return ImageSetImage(
      imageSetImageId: page.imageSetImageId,
      imageSetId: page.imageSetId,
      libraryId: page.libraryId,
      carrierRelativePath: page.carrierRelativePath,
      memberPath: page.memberPath,
      carrierKind: page.carrierKind,
      name: page.name,
    );
  }
}
