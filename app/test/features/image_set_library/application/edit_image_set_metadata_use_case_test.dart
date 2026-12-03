import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_metadata_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets_patch.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_metadata_form.dart';

const ImageSet _set = ImageSet(
  imageSetId: 'a',
  libraryId: 'l',
  relativePath: 'alpha',
  name: 'alpha',
  isRoot: false,
);

void main() {
  test('applyMetadataForm writes only changed fields from entity diff', () async {
    final List<String> names = <String>[];
    final List<bool> locks = <bool>[];
    final List<ImageSetFacetsPatch> facets = <ImageSetFacetsPatch>[];
    final EditImageSetMetadataUseCase useCase = EditImageSetMetadataUseCase(
      updateName: (String id, String name) async {
        names.add('$id:$name');
      },
      setNameLocked: (String id, {required bool locked}) async {
        locks.add(locked);
      },
      updateFacets: (String id, ImageSetFacetsPatch patch) async {
        facets.add(patch);
      },
    );

    final ImageSetMetadataApplyResult unchanged = await useCase
        .applyMetadataForm(
          original: _set,
          currentFacets: ImageSetFacets.empty,
          form: ImageSetMetadataForm.from(
            imageSet: _set,
            facets: ImageSetFacets.empty,
          ),
        );
    expect(unchanged, isA<ImageSetMetadataApplySucceeded>());
    expect((unchanged as ImageSetMetadataApplySucceeded).persisted, isFalse);
    expect(names, isEmpty);

    final ImageSetMetadataApplyResult renamed = await useCase.applyMetadataForm(
      original: _set,
      currentFacets: ImageSetFacets.empty,
      form: ImageSetMetadataForm.from(
        imageSet: _set,
        facets: ImageSetFacets.empty,
      ).copyWith(name: 'renamed'),
    );
    expect(
      renamed,
      isA<ImageSetMetadataApplySucceeded>()
          .having(
            (ImageSetMetadataApplySucceeded r) => r.nameChanged,
            'nameChanged',
            isTrue,
          )
          .having(
            (ImageSetMetadataApplySucceeded r) => r.nameLocked,
            'nameLocked',
            isTrue,
          ),
    );
    expect(names, <String>['a:renamed']);
    expect(locks, isEmpty);

    final ImageSetMetadataApplyResult unlocked = await useCase
        .applyMetadataForm(
          original: _set.copyWith(nameLocked: true),
          currentFacets: ImageSetFacets.empty,
          form: ImageSetMetadataForm.from(
            imageSet: _set.copyWith(nameLocked: true),
            facets: ImageSetFacets.empty,
          ).copyWith(nameLocked: false),
        );
    expect(unlocked, isA<ImageSetMetadataApplySucceeded>());
    expect(locks, <bool>[false]);

    final ImageSetMetadataApplyResult authorsCleared = await useCase
        .applyMetadataForm(
          original: _set,
          currentFacets: const ImageSetFacets(authors: <String>['Alice']),
          form: ImageSetMetadataForm.from(
            imageSet: _set,
            facets: const ImageSetFacets(authors: <String>['Alice']),
          ).copyWith(authors: <String>[]),
        );
    expect(authorsCleared, isA<ImageSetMetadataApplySucceeded>());
    expect(facets.single.authors, isEmpty);
  });

  test('applyMetadataForm returns invalid without writing', () async {
    var wrote = false;
    final EditImageSetMetadataUseCase useCase = EditImageSetMetadataUseCase(
      updateName: (String id, String name) async {
        wrote = true;
      },
      setNameLocked: (String id, {required bool locked}) async {
        wrote = true;
      },
      updateFacets: (String id, ImageSetFacetsPatch patch) async {
        wrote = true;
      },
    );
    final ImageSetMetadataApplyResult result = await useCase.applyMetadataForm(
      original: _set,
      currentFacets: ImageSetFacets.empty,
      form: ImageSetMetadataForm.from(
        imageSet: _set,
        facets: ImageSetFacets.empty,
      ).copyWith(name: '  '),
    );
    expect(result, isA<ImageSetMetadataApplyInvalid>());
    expect(wrote, isFalse);
  });
}
