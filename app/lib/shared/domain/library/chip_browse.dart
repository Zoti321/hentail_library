import 'dart:convert';

import 'package:collection/collection.dart';

enum ChipMode { any, all, exclude, unassigned }

class ChipCondition {
  const ChipCondition(this.catalogId, this.mode, this.ids);
  final int catalogId;
  final ChipMode mode;
  final Set<int> ids;
  @override
  bool operator ==(Object other) =>
      other is ChipCondition &&
      catalogId == other.catalogId &&
      mode == other.mode &&
      const SetEquality<int>().equals(ids, other.ids);
  @override
  int get hashCode =>
      Object.hash(catalogId, mode, Object.hashAllUnordered(ids));
}

class ChipBrowse {
  const ChipBrowse({this.filters = const [], this.groupCatalogId});
  final List<ChipCondition> filters;
  final int? groupCatalogId;

  bool get isActive => filters.isNotEmpty || groupCatalogId != null;
  ChipBrowse groupBy(int? id) =>
      ChipBrowse(filters: filters, groupCatalogId: id);
  ChipBrowse replace(int catalogId, ChipCondition? value) => ChipBrowse(
    filters: [...filters.where((f) => f.catalogId != catalogId), ?value],
    groupCatalogId: groupCatalogId,
  );

  String encode() => jsonEncode({
    'filters': [
      for (final f in filters) [f.catalogId, f.mode.name, f.ids.toList()],
    ],
    'group': groupCatalogId,
  });
  static ChipBrowse decode(String? text) {
    if (text == null) return const ChipBrowse();
    try {
      final json = jsonDecode(text);
      if (json is! Map<String, dynamic> || json['filters'] is! List) {
        return const ChipBrowse();
      }
      final filters = <ChipCondition>[];
      for (final item in json['filters'] as List<dynamic>) {
        if (item case [int catalogId, String mode, List<dynamic> ids]) {
          final match = ChipMode.values.asNameMap()[mode];
          if (match != null) {
            filters.add(
              ChipCondition(catalogId, match, ids.whereType<int>().toSet()),
            );
          }
        }
      }
      return ChipBrowse(
        filters: filters,
        groupCatalogId: json['group'] is int ? json['group'] as int : null,
      );
    } on FormatException {
      return const ChipBrowse();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ChipBrowse &&
      groupCatalogId == other.groupCatalogId &&
      const ListEquality<ChipCondition>().equals(filters, other.filters);
  @override
  int get hashCode => Object.hash(groupCatalogId, Object.hashAll(filters));
}
