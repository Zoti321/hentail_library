import 'package:hentai_library/features/comic/domain/bulk_published_at_text_specification.dart';
import 'package:hentai_library/features/comic/domain/comic.dart';
import 'package:hentai_library/features/comic/domain/comic_metadata_normalization.dart';
import 'package:hentai_library/features/comic/domain/value_objects/content_rating.dart';
import 'package:hentai_library/features/library_admin/public/library_admin_cross_feature_types.dart';

enum BulkMetadataEditFieldKind {
  description,
  publishedAt,
  contentRating,
  languages,
  authors,
  tags,
  parodies,
  characters,
}

class BulkMetadataEditMultiValueFieldState {
  ComicMetadataBulkMultiValueOp op = ComicMetadataBulkMultiValueOp.add;
  List<String> values = const <String>[];
  bool mixedValues = false;
}

class BulkMetadataEditScalarFieldState {
  ComicMetadataBulkScalarOp op = ComicMetadataBulkScalarOp.replace;
  bool mixedValues = false;
  String description = '';
  String publishedAtText = '';

  DateTime? get publishedAt =>
      switch (BulkPublishedAtTextSpecification.parse(publishedAtText)) {
        BulkPublishedAtTextValue(:final value) => value,
        BulkPublishedAtTextAbsent() || BulkPublishedAtTextInvalid() => null,
      };
}

class BulkMetadataEditContentRatingFieldState {
  bool isR18 = false;
  bool mixedValues = false;
}

/// Comic 批量元数据草稿；merge 语义仍在 Rust（ADR-0022）。
///
/// UI 只改字段与 dirty 集合；[validate] / [buildPatch] 为纯结果。
final class BulkMetadataEditSession {
  BulkMetadataEditSession();

  final Map<BulkMetadataEditFieldKind, BulkMetadataEditMultiValueFieldState>
  multiFields =
      <BulkMetadataEditFieldKind, BulkMetadataEditMultiValueFieldState>{
        for (final BulkMetadataEditFieldKind kind
            in <BulkMetadataEditFieldKind>[
              BulkMetadataEditFieldKind.tags,
              BulkMetadataEditFieldKind.authors,
              BulkMetadataEditFieldKind.languages,
              BulkMetadataEditFieldKind.parodies,
              BulkMetadataEditFieldKind.characters,
            ])
          kind: BulkMetadataEditMultiValueFieldState(),
      };

  final BulkMetadataEditScalarFieldState descriptionField =
      BulkMetadataEditScalarFieldState();
  final BulkMetadataEditScalarFieldState publishedAtField =
      BulkMetadataEditScalarFieldState();
  final BulkMetadataEditContentRatingFieldState contentRatingField =
      BulkMetadataEditContentRatingFieldState();

  final Set<BulkMetadataEditFieldKind> dirtyFields =
      <BulkMetadataEditFieldKind>{};

  void applyMixedHintsFromComics(List<Comic> comics) {
    multiFields[BulkMetadataEditFieldKind.tags]!.mixedValues = _isMixed(
      comics.map((Comic c) => c.tags.map((t) => t.name).toList()),
    );
    multiFields[BulkMetadataEditFieldKind.authors]!.mixedValues = _isMixed(
      comics.map((Comic c) => c.authors.map((a) => a.name).toList()),
    );
    multiFields[BulkMetadataEditFieldKind.languages]!.mixedValues = _isMixed(
      comics.map((Comic c) => List<String>.of(c.languages)),
    );
    multiFields[BulkMetadataEditFieldKind.parodies]!.mixedValues = _isMixed(
      comics.map((Comic c) => List<String>.of(c.parodies)),
    );
    multiFields[BulkMetadataEditFieldKind.characters]!.mixedValues = _isMixed(
      comics.map((Comic c) => List<String>.of(c.characters)),
    );
    contentRatingField.mixedValues = _isMixed(
      comics.map(
        (Comic c) => <String>[
          c.contentRating == ContentRating.r18 ? 'r18' : 'safe',
        ],
      ),
    );
    descriptionField.mixedValues = _isMixed(
      comics.map((Comic c) => <String>[c.description ?? '']),
    );
    publishedAtField.mixedValues = _isMixed(
      comics.map(
        (Comic c) => <String>[
          c.publishedAt?.millisecondsSinceEpoch.toString() ?? '',
        ],
      ),
    );
  }

  void markDirty(BulkMetadataEditFieldKind kind) {
    dirtyFields.add(kind);
  }

  bool isFieldDirty(BulkMetadataEditFieldKind kind) =>
      dirtyFields.contains(kind);

  bool get hasInvalidPublishedAt =>
      isFieldDirty(BulkMetadataEditFieldKind.publishedAt) &&
      publishedAtField.op == ComicMetadataBulkScalarOp.replace &&
      BulkPublishedAtTextSpecification.parse(publishedAtField.publishedAtText)
          is! BulkPublishedAtTextValue;

  /// 字段级校验 + 可提交 patch；无脏字段或非法发布日 → Invalid / Empty。
  BulkMetadataEditValidation validate() {
    if (hasInvalidPublishedAt) {
      return const BulkMetadataEditInvalid(publishedAtInvalid: true);
    }
    final ComicMetadataBulkPatch? patch = buildPatch();
    if (patch == null) {
      return const BulkMetadataEditEmpty();
    }
    return BulkMetadataEditReady(patch);
  }

  ComicMetadataBulkPatch? buildPatch() {
    if (dirtyFields.isEmpty || hasInvalidPublishedAt) {
      return null;
    }
    final BulkMetadataEditMultiValueFieldState tags =
        multiFields[BulkMetadataEditFieldKind.tags]!;
    final BulkMetadataEditMultiValueFieldState authors =
        multiFields[BulkMetadataEditFieldKind.authors]!;
    final BulkMetadataEditMultiValueFieldState languages =
        multiFields[BulkMetadataEditFieldKind.languages]!;
    final BulkMetadataEditMultiValueFieldState parodies =
        multiFields[BulkMetadataEditFieldKind.parodies]!;
    final BulkMetadataEditMultiValueFieldState characters =
        multiFields[BulkMetadataEditFieldKind.characters]!;

    return ComicMetadataBulkPatch(
      tags: dirtyFields.contains(BulkMetadataEditFieldKind.tags)
          ? ComicMetadataBulkMultiValuePatch(op: tags.op, values: tags.values)
          : null,
      authors: dirtyFields.contains(BulkMetadataEditFieldKind.authors)
          ? ComicMetadataBulkMultiValuePatch(
              op: authors.op,
              values: authors.values,
            )
          : null,
      languages: dirtyFields.contains(BulkMetadataEditFieldKind.languages)
          ? ComicMetadataBulkMultiValuePatch(
              op: ComicMetadataBulkMultiValueOp.replace,
              values: normalizeSingleLanguage(languages.values),
            )
          : null,
      parodies: dirtyFields.contains(BulkMetadataEditFieldKind.parodies)
          ? ComicMetadataBulkMultiValuePatch(
              op: parodies.op,
              values: parodies.values,
            )
          : null,
      characters: dirtyFields.contains(BulkMetadataEditFieldKind.characters)
          ? ComicMetadataBulkMultiValuePatch(
              op: characters.op,
              values: characters.values,
            )
          : null,
      contentRating:
          dirtyFields.contains(BulkMetadataEditFieldKind.contentRating)
          ? (contentRatingField.isR18 ? 'r18' : 'safe')
          : null,
      description: dirtyFields.contains(BulkMetadataEditFieldKind.description)
          ? (descriptionField.op == ComicMetadataBulkScalarOp.clear
                ? const ComicMetadataBulkDescriptionPatch.clear()
                : ComicMetadataBulkDescriptionPatch.replace(
                    descriptionField.description,
                  ))
          : null,
      publishedAt: dirtyFields.contains(BulkMetadataEditFieldKind.publishedAt)
          ? (publishedAtField.op == ComicMetadataBulkScalarOp.clear
                ? const ComicMetadataBulkPublishedAtPatch.clear()
                : ComicMetadataBulkPublishedAtPatch.replace(
                    publishedAtField.publishedAt!,
                  ))
          : null,
    );
  }

  static bool _isMixed(Iterable<List<String>> lists) {
    final Iterator<List<String>> it = lists.iterator;
    if (!it.moveNext()) {
      return false;
    }
    final List<String> first = List<String>.of(it.current)..sort();
    while (it.moveNext()) {
      final List<String> next = List<String>.of(it.current)..sort();
      if (!_listEquals(first, next)) {
        return true;
      }
    }
    return false;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }
}

sealed class BulkMetadataEditValidation {
  const BulkMetadataEditValidation();
}

final class BulkMetadataEditInvalid extends BulkMetadataEditValidation {
  const BulkMetadataEditInvalid({this.publishedAtInvalid = false});

  final bool publishedAtInvalid;
}

final class BulkMetadataEditEmpty extends BulkMetadataEditValidation {
  const BulkMetadataEditEmpty();
}

final class BulkMetadataEditReady extends BulkMetadataEditValidation {
  const BulkMetadataEditReady(this.patch);

  final ComicMetadataBulkPatch patch;
}
