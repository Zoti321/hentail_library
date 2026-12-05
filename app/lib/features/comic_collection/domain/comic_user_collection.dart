/// User-defined comic collection within a single comic library.
class ComicUserCollection {
  const ComicUserCollection({
    required this.collectionId,
    required this.libraryId,
    required this.name,
    required this.memberComicIds,
  });

  final String collectionId;
  final String libraryId;
  final String name;
  final List<String> memberComicIds;

  int get memberCount => memberComicIds.length;
}
