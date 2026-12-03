import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_metadata_form.dart';

const ImageSet _set = ImageSet(
  imageSetId: 'a',
  libraryId: 'l',
  relativePath: 'alpha',
  name: 'alpha',
  isRoot: false,
);

void main() {
  test('validate rejects empty name after normalize', () {
    final ImageSetMetadataForm form = ImageSetMetadataForm.from(
      imageSet: _set,
      facets: ImageSetFacets.empty,
    ).copyWith(name: '   ');
    expect(form.validate().isValid, isFalse);
    expect(
      _set.metadataDiffAgainst(form, currentFacets: ImageSetFacets.empty),
      isA<ImageSetMetadataDraftInvalid>(),
    );
  });

  test('name change omits nameLocked patch', () {
    final ImageSetMetadataDraftDiff diff = _set.metadataDiffAgainst(
      ImageSetMetadataForm.from(
        imageSet: _set,
        facets: ImageSetFacets.empty,
      ).copyWith(name: 'renamed', nameLocked: true),
      currentFacets: ImageSetFacets.empty,
    );
    expect(
      diff,
      isA<ImageSetMetadataDraftChanges>()
          .having(
            (ImageSetMetadataDraftChanges c) => c.name,
            'name',
            'renamed',
          )
          .having(
            (ImageSetMetadataDraftChanges c) => c.nameLocked,
            'nameLocked',
            isNull,
          ),
    );
  });

  test('lock-only change emits nameLocked patch', () {
    final ImageSet locked = _set.copyWith(nameLocked: true);
    final ImageSetMetadataDraftDiff diff = locked.metadataDiffAgainst(
      ImageSetMetadataForm.from(
        imageSet: locked,
        facets: ImageSetFacets.empty,
      ).copyWith(nameLocked: false),
      currentFacets: ImageSetFacets.empty,
    );
    expect(
      diff,
      isA<ImageSetMetadataDraftChanges>()
          .having((ImageSetMetadataDraftChanges c) => c.name, 'name', isNull)
          .having(
            (ImageSetMetadataDraftChanges c) => c.nameLocked,
            'nameLocked',
            isFalse,
          ),
    );
  });

  test('authors-only change emits authors patch', () {
    const ImageSetFacets baseline = ImageSetFacets(authors: <String>['Alice']);
    final ImageSetMetadataDraftDiff diff = _set.metadataDiffAgainst(
      ImageSetMetadataForm.from(
        imageSet: _set,
        facets: baseline,
      ).copyWith(authors: <String>[]),
      currentFacets: baseline,
    );
    expect(
      diff,
      isA<ImageSetMetadataDraftChanges>().having(
        (ImageSetMetadataDraftChanges c) => c.authors,
        'authors',
        isEmpty,
      ),
    );
  });

  test('unchanged draft', () {
    expect(
      _set.metadataDiffAgainst(
        ImageSetMetadataForm.from(
          imageSet: _set,
          facets: ImageSetFacets.empty,
        ),
        currentFacets: ImageSetFacets.empty,
      ),
      isA<ImageSetMetadataDraftUnchanged>(),
    );
  });
}
