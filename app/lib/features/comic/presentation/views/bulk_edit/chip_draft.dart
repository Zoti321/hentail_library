import 'package:flutter/foundation.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';

/// Positive IDs are persistent catalogs. The remaining fields are independent.
@immutable
class ChipField {
  const ChipField.catalog(this.id);
  static const authors = ChipField.catalog(0);
  static const languages = ChipField.catalog(-1);
  static const rating = ChipField.catalog(-2);
  static const description = ChipField.catalog(-3);
  static const date = ChipField.catalog(-4);
  final int id;

  @override
  bool operator ==(Object other) => other is ChipField && id == other.id;
  @override
  int get hashCode => id.hashCode;

  Set<Object> read(ComicChipSnapshot comic) => switch (this) {
    authors => {...comic.authorIds},
    languages => {...comic.languages},
    rating => {comic.contentRating},
    description => {?comic.description},
    date => {?comic.publishedAt},
    _ => {
      for (final c in comic.catalogs)
        if (c.catalogId == id) ...c.chipIds,
    },
  };
}

typedef _Row = Map<ChipField, Set<Object>>;
typedef _Patch = Map<String, _Row>;

/// Immutable snapshots of only changed cells. A multi-comic edit is one undo.
class ChipDraft {
  ChipDraft(this.baseline);
  final ComicChipSelection baseline;
  final _history = <_Patch>[{}];
  int _cursor = 0;
  _Patch get _patch => _history[_cursor];
  bool get canUndo => _cursor > 0;
  bool get canRedo => _cursor + 1 < _history.length;
  void undo() {
    if (canUndo) _cursor--;
  }

  void redo() {
    if (canRedo) _cursor++;
  }

  int get affected => _patch.length;
  bool changed(ChipField field) =>
      _patch.values.any((row) => row.containsKey(field));
  Set<Object> values(ComicChipSnapshot comic, ChipField field) =>
      _patch[comic.comicId]?[field] ?? field.read(comic);
  int count(ChipField field, Object? value) => baseline.comics
      .where(
        (c) => value == null
            ? values(c, field).isEmpty
            : values(c, field).contains(value),
      )
      .length;

  Set<Object> changedValues(ChipField field) {
    final result = <Object>{};
    for (final c in baseline.comics) {
      final after = _patch[c.comicId]?[field];
      if (after == null) continue;
      final before = field.read(c);
      result.addAll(before.difference(after));
      result.addAll(after.difference(before));
    }
    return result;
  }

  void _edit(
    ChipField field,
    Set<Object> Function(ComicChipSnapshot, Set<Object>) edit,
  ) {
    final next = {..._patch};
    var changed = false;
    for (final c in baseline.comics) {
      final old = values(c, field);
      final value = edit(c, old);
      if (setEquals(old, value)) continue;
      changed = true;
      final row = <ChipField, Set<Object>>{...?next[c.comicId]};
      if (setEquals(field.read(c), value)) {
        row.remove(field);
      } else {
        row[field] = Set.unmodifiable(value);
      }
      if (row.isEmpty) {
        next.remove(c.comicId);
      } else {
        next[c.comicId] = row;
      }
    }
    if (!changed) return;
    _history.length = _cursor + 1;
    _history.add(next);
    _cursor++;
  }

  void toggle(
    ChipField field,
    Object value,
    bool selected, {
    String? comic,
    bool single = false,
  }) => _edit(field, (c, current) {
    if (comic != null && comic != c.comicId) return current;
    if (!selected) return current.difference({value});
    return {if (!single) ...current, value};
  });
  void replace(ChipField field, Set<Object> values) =>
      _edit(field, (_, _) => values);
  void revert(ChipField field, {Object? value}) => _edit(field, (c, current) {
    final original = field.read(c);
    if (value == null) return original;
    return {
      ...current.difference({value}),
      if (original.contains(value)) value,
    };
  });

  List<ComicChipDraft> get changes => [
    for (final c in baseline.comics)
      if (_patch[c.comicId] case final row?)
        ComicChipDraft(
          comicId: c.comicId,
          catalogs: {
            for (final e in row.entries)
              if (e.key.id > 0) e.key.id: e.value.cast<int>().toList(),
          },
          authorIds: row[ChipField.authors]?.cast<int>().toList(),
          languages: row[ChipField.languages]?.cast<String>().toList(),
          contentRating: row[ChipField.rating]?.single as String?,
          description:
              row[ChipField.description]?.cast<String>().firstOrNull ??
              (row.containsKey(ChipField.description) ? '' : null),
          publishedAt: row[ChipField.date]?.cast<int>().firstOrNull,
          clearPublishedAt: row[ChipField.date]?.isEmpty ?? false,
        ),
  ];
}
