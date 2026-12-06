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
  for (final bool originalLock in [false, true]) {
    for (final bool requestedLock in [false, true]) {
      test(
        'renaming projects a locked name with originalLock=$originalLock, requestedLock=$requestedLock',
        () {
          final original = _set.copyWith(nameLocked: originalLock);
          final diff = original.metadataDiffAgainst(
            ImageSetMetadataForm(
              name: ' accepted ',
              nameLocked: requestedLock,
              authors: [],
            ),
            currentFacets: ImageSetFacets.empty,
          ) as ImageSetMetadataDraftChanges;

          expect(diff.name, 'accepted');
          expect(diff.nameLocked, isNull);
          expect(diff.updated.name, 'accepted');
          expect(diff.updated.nameLocked, isTrue);
          expect(diff.updated.imageSetId, original.imageSetId);
          expect(diff.updated.libraryId, original.libraryId);
          expect(diff.updated.relativePath, original.relativePath);
          expect(diff.updated.isRoot, original.isRoot);
        },
      );
    }

    test('lock-only changes project the accepted lock from $originalLock', () {
      final original = _set.copyWith(nameLocked: originalLock);
      final diff = original.metadataDiffAgainst(
        ImageSetMetadataForm(
          name: original.name,
          nameLocked: !originalLock,
          authors: [],
        ),
        currentFacets: ImageSetFacets.empty,
      ) as ImageSetMetadataDraftChanges;

      expect(diff.name, isNull);
      expect(diff.nameLocked, !originalLock);
      expect(diff.updated.name, original.name);
      expect(diff.updated.nameLocked, !originalLock);
    });

    test(
      'author-only changes retain the original projection with lock=$originalLock',
      () {
        final original = _set.copyWith(nameLocked: originalLock);
        final diff = original.metadataDiffAgainst(
          ImageSetMetadataForm(
            name: original.name,
            nameLocked: originalLock,
            authors: ['Alice'],
          ),
          currentFacets: ImageSetFacets.empty,
        ) as ImageSetMetadataDraftChanges;

        expect(diff.updated, same(original));
        expect(diff.authors, ['Alice']);
      },
    );
  }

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
          .having((ImageSetMetadataDraftChanges c) => c.name, 'name', 'renamed')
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
        ImageSetMetadataForm.from(imageSet: _set, facets: ImageSetFacets.empty),
        currentFacets: ImageSetFacets.empty,
      ),
      isA<ImageSetMetadataDraftUnchanged>(),
    );
  });
}
