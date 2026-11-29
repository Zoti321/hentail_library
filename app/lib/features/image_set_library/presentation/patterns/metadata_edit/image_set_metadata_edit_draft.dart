import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';

class ImageSetMetadataEditDraft {
  const ImageSetMetadataEditDraft({
    required this.name,
    required this.nameLocked,
    required this.authors,
  });

  factory ImageSetMetadataEditDraft.from({
    required ImageSet imageSet,
    required ImageSetFacets facets,
  }) => ImageSetMetadataEditDraft(
    name: imageSet.name,
    nameLocked: imageSet.nameLocked,
    authors: List<String>.from(facets.authors),
  );

  final String name;
  final bool nameLocked;
  final List<String> authors;

  ImageSetMetadataEditDraft copyWith({
    String? name,
    bool? nameLocked,
    List<String>? authors,
  }) => ImageSetMetadataEditDraft(
    name: name ?? this.name,
    nameLocked: nameLocked ?? this.nameLocked,
    authors: authors ?? List<String>.from(this.authors),
  );
}
