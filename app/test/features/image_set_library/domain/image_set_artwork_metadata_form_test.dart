import 'package:hentai_library/features/image_set_library/domain/artwork_link_specification.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork_metadata_form.dart';
import 'package:test/test.dart';

ImageSetArtwork _artwork({
  String title = '作品',
  List<String> links = const <String>[],
}) {
  return ImageSetArtwork(
    artworkId: 'a1',
    title: title,
    pageImageIds: const <String>['p1'],
    links: links,
  );
}

void main() {
  group('ArtworkLinkSpecification', () {
    test('parses http(s) urls and rejects blank or non-http', () {
      expect(
        ArtworkLinkSpecification.parse(' https://a.example/x '),
        isA<ArtworkLinkOk>().having(
          (ArtworkLinkOk v) => v.url,
          'url',
          'https://a.example/x',
        ),
      );
      expect(
        ArtworkLinkSpecification.parse(''),
        isA<ArtworkLinkInvalid>().having(
          (ArtworkLinkInvalid v) => v.issue,
          'issue',
          ArtworkLinkIssue.empty,
        ),
      );
      expect(
        ArtworkLinkSpecification.parse('ftp://a.example'),
        isA<ArtworkLinkInvalid>(),
      );
    });
  });

  group('ImageSetArtwork.metadataDiffAgainst', () {
    test('invalid blank title', () {
      final diff = _artwork().metadataDiffAgainst(
        ImageSetArtworkMetadataForm(
          title: '  ',
          links: const <String>[],
          facets: ImageSetArtworkFacets.empty,
        ),
        currentFacets: ImageSetArtworkFacets.empty,
      );
      expect(diff, isA<ImageSetArtworkMetadataDraftInvalid>());
    });

    test('unchanged when normalized draft matches', () {
      final artwork = _artwork(
        title: '作品',
        links: const <String>['https://a.example'],
      );
      final facets = const ImageSetArtworkFacets(tags: <String>['t']);
      expect(
        artwork.metadataDiffAgainst(
          ImageSetArtworkMetadataForm.fromArtwork(artwork, facets).copyWith(
            title: ' 作品 ',
            links: const <String>[' https://a.example '],
          ),
          currentFacets: facets,
        ),
        isA<ImageSetArtworkMetadataDraftUnchanged>(),
      );
    });

    test('emits only changed fields', () {
      final artwork = _artwork();
      final facets = ImageSetArtworkFacets.empty;
      final diff =
          artwork.metadataDiffAgainst(
                ImageSetArtworkMetadataForm(
                  title: '新标题',
                  links: const <String>['https://b.example'],
                  facets: const ImageSetArtworkFacets(
                    tags: <String>['tag'],
                  ),
                ),
                currentFacets: facets,
              )
              as ImageSetArtworkMetadataDraftChanges;
      expect(diff.title, '新标题');
      expect(diff.links, <String>['https://b.example']);
      expect(diff.facets?.tags, <String>['tag']);
    });
  });

  group('ImageSetArtworkMetadataForm.tryAddLink', () {
    test('appends valid url and rejects over limit', () {
      final ImageSetArtworkMetadataForm form = ImageSetArtworkMetadataForm(
        title: 't',
        links: const <String>[],
        facets: ImageSetArtworkFacets.empty,
      );
      final added = form.tryAddLink('https://a.example');
      expect(added.error, isNull);
      expect(added.form.links, <String>['https://a.example']);

      final ImageSetArtworkMetadataForm full = form.copyWith(
        links: List<String>.filled(
          ArtworkLinkSpecification.maxLinks,
          'https://a.example',
        ),
      );
      expect(
        full.tryAddLink('https://b.example').error,
        ArtworkLinkIssue.limitReached,
      );
    });
  });
}
