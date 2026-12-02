import 'package:hentai_library/features/series/domain/value_objects/serialization_status.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/features/series/domain/series_planned_count_specification.dart';

part 'series_metadata_form.freezed.dart';

/// Series 用户元数据编辑草稿（名称、连载状态、计划总卷数原始文本）。
///
/// 语义迁移（应用到实体、与实体求差异）在 [Series] 上；
/// 本类型只保留草稿编辑操作、字段级 [validate] 与 [normalized]。
@freezed
abstract class SeriesMetadataForm with _$SeriesMetadataForm {
  factory SeriesMetadataForm({
    required String name,
    required SerializationStatus serializationStatus,
    @Default('') String totalCountText,
  }) = _SeriesMetadataForm;

  factory SeriesMetadataForm.fromSeries(Series series) {
    return SeriesMetadataForm(
      name: series.name,
      serializationStatus: series.serializationStatus,
      totalCountText: series.totalCount?.toString() ?? '',
    );
  }
}

/// 字段级校验结果；[isValid] 为 true 时方可落库。
@freezed
abstract class SeriesMetadataFormValidation
    with _$SeriesMetadataFormValidation {
  const factory SeriesMetadataFormValidation({
    String? nameError,
    String? totalCountError,
  }) = _SeriesMetadataFormValidation;

  const SeriesMetadataFormValidation._();

  bool get isValid => nameError == null && totalCountError == null;
}

extension SeriesMetadataFormOps on SeriesMetadataForm {
  /// trim 名称与计划卷数文本。
  SeriesMetadataForm get normalized => copyWith(
    name: name.trim(),
    totalCountText: totalCountText.trim(),
  );

  /// 一次算出全部字段错误（可同时亮 name + totalCount）。
  SeriesMetadataFormValidation validate() {
    final SeriesMetadataForm ready = normalized;
    return SeriesMetadataFormValidation(
      nameError: ready.name.isEmpty ? '系列名称不能为空' : null,
      totalCountError: SeriesPlannedCountSpecification.errorMessage(
        SeriesPlannedCountSpecification.parse(ready.totalCountText),
      ),
    );
  }
}

sealed class SeriesMetadataDraftDiff {
  const SeriesMetadataDraftDiff();
}

final class SeriesMetadataDraftInvalid extends SeriesMetadataDraftDiff {
  const SeriesMetadataDraftInvalid(this.validation);
  final SeriesMetadataFormValidation validation;
}

final class SeriesMetadataDraftUnchanged extends SeriesMetadataDraftDiff {
  const SeriesMetadataDraftUnchanged();
}

final class SeriesMetadataDraftChanges extends SeriesMetadataDraftDiff {
  const SeriesMetadataDraftChanges({
    this.name,
    this.serializationStatus,
    this.totalCount,
    this.clearTotalCount = false,
  });
  final String? name;
  final SerializationStatus? serializationStatus;
  final int? totalCount;
  final bool clearTotalCount;
}
