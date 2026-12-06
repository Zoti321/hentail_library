import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/mappers/image_set_frb_mapper.dart';
import 'package:hentai_library/src/rust/api/image_set.dart' as rust;
import 'package:test/test.dart';

void main() {
  test('imageSetLibraryGatesFromFrb maps resourceMutation', () {
    const rust.ImageSetLibraryGatesDto dto = rust.ImageSetLibraryGatesDto(
      resourceMutation: true,
    );
    final ImageSetLibraryGates gates = imageSetLibraryGatesFromFrb(dto);
    expect(gates.resourceMutation, isTrue);
  });

  test('imageSetImage round-trip keeps carrier fields', () {
    const rust.ImageSetImageDto dto = rust.ImageSetImageDto(
      imageSetImageId: 'img',
      imageSetId: 'set',
      libraryId: 'lib',
      carrierRelativePath: 'album/0001.jpg',
      memberPath: '',
      carrierKind: 'loose',
      name: '0001.jpg',
      width: 200,
      height: 100,
    );
    final ImageSetImage image = imageSetImageFromFrb(dto);
    final rust.ImageSetImageDto back = imageSetImageToFrb(image);
    expect(back.imageSetImageId, dto.imageSetImageId);
    expect(back.carrierRelativePath, dto.carrierRelativePath);
    expect(back.carrierKind, dto.carrierKind);
    expect(back.name, dto.name);
    expect(image.width, 200);
    expect(image.height, 100);
    expect(back.width, 200);
    expect(back.height, 100);
  });
}
