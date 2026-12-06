/// Replace-all author patch for Image set metadata edit (`null` = leave unchanged).
/// Tag / Parody / Character are Artwork-scoped (ADR-0079 §14); Image set values are read-only.
class ImageSetFacetsPatch {
  const ImageSetFacetsPatch({this.authors});

  final List<String>? authors;
}
