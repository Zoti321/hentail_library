import 'package:hentai_library/features/image_set_library/domain/artwork_link_specification.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';

/// Artwork 元数据编辑草稿（标题 / 外链 / Tag·Parody·Character）。
///
/// 语义迁移（与实体求差异）在 [ImageSetArtwork.metadataDiffAgainst]；
/// 本类型只保留草稿编辑操作、字段级 [validate] 与 [normalized]。
final class ImageSetArtworkMetadataForm {
  const ImageSetArtworkMetadataForm({
    required this.title,
    required this.links,
    required this.facets,
  });

  factory ImageSetArtworkMetadataForm.fromArtwork(
    ImageSetArtwork artwork,
    ImageSetArtworkFacets facets,
  ) {
    return ImageSetArtworkMetadataForm(
      title: artwork.title,
      links: List<String>.of(artwork.links),
      facets: facets,
    );
  }

  final String title;
  final List<String> links;
  final ImageSetArtworkFacets facets;

  ImageSetArtworkMetadataForm copyWith({
    String? title,
    List<String>? links,
    ImageSetArtworkFacets? facets,
  }) {
    return ImageSetArtworkMetadataForm(
      title: title ?? this.title,
      links: links ?? this.links,
      facets: facets ?? this.facets,
    );
  }

  /// trim 标题；外链 trim 且丢弃空白项（不改顺序）。
  ImageSetArtworkMetadataForm get normalized {
    return ImageSetArtworkMetadataForm(
      title: title.trim(),
      links: <String>[
        for (final String link in links)
          if (link.trim().isNotEmpty) link.trim(),
      ],
      facets: facets,
    );
  }

  ImageSetArtworkMetadataFormValidation validate() {
    final ImageSetArtworkMetadataForm ready = normalized;
    String? titleError;
    if (ready.title.isEmpty) {
      titleError = '作品标题不能为空';
    }

    String? linksError;
    if (ready.links.length > ArtworkLinkSpecification.maxLinks) {
      linksError = '外链不能超过 ${ArtworkLinkSpecification.maxLinks} 条';
    } else {
      for (final String link in ready.links) {
        if (ArtworkLinkSpecification.parse(link) is ArtworkLinkInvalid) {
          linksError = '外链须为有效的 http(s) URL';
          break;
        }
      }
    }

    return ImageSetArtworkMetadataFormValidation(
      titleError: titleError,
      linksError: linksError,
    );
  }

  /// 追加一条外链；非法或超限时返回原表单并由 [error] 说明。
  ({ImageSetArtworkMetadataForm form, ArtworkLinkIssue? error}) tryAddLink(
    String raw,
  ) {
    if (!ArtworkLinkSpecification.canAcceptAnother(links.length)) {
      return (form: this, error: ArtworkLinkIssue.limitReached);
    }
    return switch (ArtworkLinkSpecification.parse(raw)) {
      ArtworkLinkInvalid(:final issue) => (form: this, error: issue),
      ArtworkLinkOk(:final url) => (
        form: copyWith(links: <String>[...links, url]),
        error: null,
      ),
    };
  }
}

final class ImageSetArtworkMetadataFormValidation {
  const ImageSetArtworkMetadataFormValidation({
    this.titleError,
    this.linksError,
  });

  final String? titleError;
  final String? linksError;

  bool get isValid => titleError == null && linksError == null;
}

sealed class ImageSetArtworkMetadataDraftDiff {
  const ImageSetArtworkMetadataDraftDiff();
}

final class ImageSetArtworkMetadataDraftInvalid
    extends ImageSetArtworkMetadataDraftDiff {
  const ImageSetArtworkMetadataDraftInvalid(this.validation);

  final ImageSetArtworkMetadataFormValidation validation;
}

final class ImageSetArtworkMetadataDraftUnchanged
    extends ImageSetArtworkMetadataDraftDiff {
  const ImageSetArtworkMetadataDraftUnchanged();
}

/// 仅含相对原 Artwork / facets 发生变化的字段；`null` 表示不提交。
final class ImageSetArtworkMetadataDraftChanges
    extends ImageSetArtworkMetadataDraftDiff {
  const ImageSetArtworkMetadataDraftChanges({
    this.title,
    this.links,
    this.facets,
  });

  final String? title;
  final List<String>? links;
  final ImageSetArtworkFacets? facets;
}
