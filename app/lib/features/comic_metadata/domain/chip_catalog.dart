enum MetadataChipSort { name, usage }

/// Stable metadata identity. Author, Language and Series retain separate types.
class ChipCatalog {
  const ChipCatalog({
    required this.id,
    required this.name,
    this.semantic,
    this.icon = '',
    this.color = '',
    this.sortOrder = 0,
    this.visible = true,
    this.singleSelect = false,
  });
  factory ChipCatalog.fromJson(Map<String, dynamic> json) => ChipCatalog(
    id: json['id'] as int,
    name: json['name'] as String,
    semantic: json['semantic'] as String?,
    icon: json['icon'] as String,
    color: json['color'] as String,
    sortOrder: json['sort_order'] as int,
    visible: json['visible'] as bool,
    singleSelect: json['single_select'] as bool,
  );
  final int id;
  final String name;
  final String? semantic;
  final String icon;
  final String color;
  final int sortOrder;
  final bool visible;
  final bool singleSelect;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'semantic': semantic,
    'icon': icon,
    'color': color,
    'sort_order': sortOrder,
    'visible': visible,
    'single_select': singleSelect,
  };
}

class ChipAlias {
  const ChipAlias(this.name);
  final String name;
  Map<String, dynamic> toJson() => {'name': name};
}

class MetadataChip {
  MetadataChip.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      catalogId = json['catalog_id'] as int,
      name = json['name'] as String,
      description = json['description'] as String,
      aliases = (json['aliases'] as List<dynamic>)
          .map((a) => ChipAlias((a as Map<String, dynamic>)['name'] as String))
          .toList(growable: false),
      comicIds = List<String>.from(json['comic_ids'] as List<dynamic>),
      artworkIds = List<String>.from(json['artwork_ids'] as List<dynamic>);
  final int id;
  final int catalogId;
  final String name;
  final String description;
  final List<ChipAlias> aliases;
  final List<String> comicIds;
  final List<String> artworkIds;
  int get usageCount => comicIds.length + artworkIds.length;
}

class ComicCatalogValue {
  ComicCatalogValue.fromJson(Map<String, dynamic> json)
    : catalogId = json['catalog_id'] as int,
      chipIds = List<int>.from(json['chip_ids'] as List<dynamic>),
      locked = json['locked'] as bool;
  final int catalogId;
  final List<int> chipIds;
  final bool locked;
  Map<String, dynamic> toJson() => {
    'catalog_id': catalogId,
    'chip_ids': chipIds,
    'locked': locked,
  };
}

/// Initial selection values are kept intact for Core's stale-draft validation.
class ComicChipSnapshot {
  ComicChipSnapshot.fromJson(Map<String, dynamic> json)
    : comicId = json['comic_id'] as String,
      authorIds = List<int>.from(json['author_ids'] as List<dynamic>),
      catalogs = (json['catalogs'] as List<dynamic>)
          .map((v) => ComicCatalogValue.fromJson(v as Map<String, dynamic>))
          .toList(growable: false),
      contentRating = json['content_rating'] as String,
      languages = List<String>.from(json['languages'] as List<dynamic>),
      description = json['description'] as String?,
      publishedAt = json['published_at'] as int?,
      scalarLocks = Map<String, bool>.from(
        json['scalar_locks'] as Map<String, dynamic>,
      );
  final String comicId;
  final List<int> authorIds;
  final List<ComicCatalogValue> catalogs;
  final String contentRating;
  final List<String> languages;
  final String? description;
  final int? publishedAt;
  final Map<String, bool> scalarLocks;
  Map<String, dynamic> toJson() => {
    'comic_id': comicId,
    'author_ids': authorIds,
    'catalogs': catalogs.map((c) => c.toJson()).toList(),
    'content_rating': contentRating,
    'languages': languages,
    'description': description,
    'published_at': publishedAt,
    'scalar_locks': scalarLocks,
  };
}

/// Null is omitted; an empty list/string explicitly clears. Final values can
/// contain additions and removals in the same category on different Comics.
class ComicChipDraft {
  const ComicChipDraft({
    required this.comicId,
    this.catalogs = const {},
    this.authorIds,
    this.contentRating,
    this.languages,
    this.description,
    this.publishedAt,
    this.clearPublishedAt = false,
  });
  final String comicId;
  final Map<int, List<int>> catalogs;
  final List<int>? authorIds;
  final String? contentRating;
  final List<String>? languages;
  final String? description;
  final int? publishedAt;
  final bool clearPublishedAt;
  Map<String, dynamic> toJson() {
    if (clearPublishedAt && publishedAt != null) {
      throw ArgumentError('Choose a date or clear');
    }
    return {
      'comic_id': comicId,
      'catalogs': catalogs.entries
          .map((e) => {'catalog_id': e.key, 'chip_ids': e.value})
          .toList(),
      if (authorIds != null) 'author_ids': authorIds,
      if (contentRating != null) 'content_rating': contentRating,
      if (languages != null) 'languages': languages,
      if (description != null) 'description': description,
      if (clearPublishedAt)
        'published_at': 'Clear'
      else if (publishedAt != null)
        'published_at': {'Set': publishedAt},
    };
  }
}

class ComicChipDiff {
  ComicChipDiff.fromJson(Map<String, dynamic> json)
    : before = ComicChipSnapshot.fromJson(
        json['before'] as Map<String, dynamic>,
      ),
      after = ComicChipSnapshot.fromJson(json['after'] as Map<String, dynamic>),
      requiresConfirmation = json['requires_confirmation'] as bool,
      catalogs = (json['catalogs'] as List<dynamic>)
          .map((v) => Map<String, dynamic>.from(v as Map<String, dynamic>))
          .toList(growable: false),
      addedAuthorIds = List<int>.from(
        json['added_author_ids'] as List<dynamic>,
      ),
      removedAuthorIds = List<int>.from(
        json['removed_author_ids'] as List<dynamic>,
      );
  final ComicChipSnapshot before;
  final ComicChipSnapshot after;
  final bool requiresConfirmation;
  final List<Map<String, dynamic>> catalogs;
  final List<int> addedAuthorIds;
  final List<int> removedAuthorIds;
}

class ComicChipPreview {
  ComicChipPreview.fromJson(Map<String, dynamic> json)
    : changes = (json['changes'] as List<dynamic>)
          .map((v) => ComicChipDiff.fromJson(v as Map<String, dynamic>))
          .toList(growable: false),
      unchanged = json['unchanged'] as int;
  final List<ComicChipDiff> changes;
  final int unchanged;
  int get affectedCount => changes.length;
  bool get requiresConfirmation => changes.any((c) => c.requiresConfirmation);
}

/// Counts only the current selection and exposes per-Comic state and single-value
/// distributions, including the unset bucket represented by null.
class ComicChipSelection {
  const ComicChipSelection(this.comics);
  final List<ComicChipSnapshot> comics;
  Map<String, bool> authorStates(int authorId) => {
    for (final comic in comics)
      comic.comicId: comic.authorIds.contains(authorId),
  };
  int authorCoverage(int authorId) =>
      authorStates(authorId).values.where((v) => v).length;
  Map<String, int> get contentRatingDistribution {
    final result = <String, int>{};
    for (final comic in comics) {
      result.update(comic.contentRating, (n) => n + 1, ifAbsent: () => 1);
    }
    return result;
  }

  Map<String, bool> chipStates(int catalogId, int chipId) => {
    for (final comic in comics)
      comic.comicId: comic.catalogs.any(
        (c) => c.catalogId == catalogId && c.chipIds.contains(chipId),
      ),
  };
  int coverage(int catalogId, int chipId) =>
      chipStates(catalogId, chipId).values.where((v) => v).length;
  Map<int?, int> distribution(int catalogId) {
    final result = <int?, int>{};
    for (final comic in comics) {
      final values = comic.catalogs
          .where((c) => c.catalogId == catalogId)
          .expand((c) => c.chipIds)
          .toList();
      if (values.length > 1) {
        throw StateError('Category is not single-select');
      }
      final value = values.isEmpty ? null : values.single;
      result.update(value, (n) => n + 1, ifAbsent: () => 1);
    }
    return result;
  }
}

class ChipResource {
  const ChipResource({
    required this.id,
    required this.title,
    required this.libraryId,
    this.imageSetId,
  });
  factory ChipResource.fromJson(Map<String, dynamic> json) => ChipResource(
    id: json['id'] as String,
    title: json['title'] as String,
    libraryId: json['library_id'] as String,
    imageSetId: json['image_set_id'] as String?,
  );
  final String id;
  final String title;
  final String libraryId;
  final String? imageSetId;
}
