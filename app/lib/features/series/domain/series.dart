import 'package:hentai_library/features/series/domain/value_objects/serialization_status.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hentai_library/features/series/domain/series_item.dart';
import 'package:hentai_library/features/series/domain/series_planned_count_specification.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_meta_locks.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_folder_info.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_metadata.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_metadata_form.dart';

part 'series.freezed.dart';

const int maxSeriesTotalCount = 2147483647;

/// Series 投影型实体（ADR-0042）：Dart 侧持构造投影、草稿应用与差异。
///
/// 事务边界与字段锁合并的权威在 Rust（ADR-0002）；
/// 本实体**不**在 Dart 复刻锁合并或写集校验。
/// 元数据草稿编辑态在 [SeriesMetadataForm]；应用/差异在本实体。
@freezed
abstract class Series with _$Series {
  factory Series({
    required String id,
    required SeriesFolderInfo folderInfo,
    required SeriesMetadata metadata,
    @Default(<SeriesItem>[]) List<SeriesItem> items,
  }) = _Series;

  const Series._();

  String get folderPath => folderInfo.folderPath;
  String get name => metadata.name;
  SerializationStatus get serializationStatus => metadata.serializationStatus;
  int? get totalCount => metadata.totalCount;
  SeriesMetaLocks get locks => metadata.locks;

  /// 把已规范化的元数据草稿应用到实体；非法时抛 [ArgumentError]。
  ///
  /// 只改 [metadata] 投影，不碰锁与成员顺序。
  Series applyMetadataDraft(SeriesMetadataForm draft) {
    final SeriesMetadataForm ready = draft.normalized;
    final SeriesMetadataFormValidation validation = ready.validate();
    if (!validation.isValid) {
      throw ArgumentError.value(
        draft,
        'draft',
        validation.nameError ?? validation.totalCountError,
      );
    }
    return copyWith(
      metadata: metadata.copyWith(
        name: ready.name,
        serializationStatus: ready.serializationStatus,
        totalCount: _plannedCountOrNull(ready.totalCountText),
      ),
    );
  }

  /// 相对本实体（原值）的同步差异：校验失败、无变化，或仅含待提交字段。
  SeriesMetadataDraftDiff metadataDiffAgainst(SeriesMetadataForm draft) {
    final SeriesMetadataForm ready = draft.normalized;
    final SeriesMetadataFormValidation validation = ready.validate();
    if (!validation.isValid) {
      return SeriesMetadataDraftInvalid(validation);
    }

    final String? namePatch = ready.name != name ? ready.name : null;
    final SerializationStatus? statusPatch =
        ready.serializationStatus != serializationStatus
        ? ready.serializationStatus
        : null;

    final int? parsedTotal = _plannedCountOrNull(ready.totalCountText);
    final int? totalCountPatch = parsedTotal != totalCount
        ? parsedTotal
        : null;
    final bool clearTotalCount =
        parsedTotal == null && totalCount != null;

    if (namePatch == null &&
        statusPatch == null &&
        totalCountPatch == null &&
        !clearTotalCount) {
      return const SeriesMetadataDraftUnchanged();
    }
    return SeriesMetadataDraftChanges(
      name: namePatch,
      serializationStatus: statusPatch,
      totalCount: totalCountPatch,
      clearTotalCount: clearTotalCount,
    );
  }

  /// 校验通过后的计划卷数；空白 → null。
  static int? _plannedCountOrNull(String totalCountText) {
    return switch (SeriesPlannedCountSpecification.parse(totalCountText)) {
      SeriesPlannedCountAbsent() => null,
      SeriesPlannedCountValue(:final value) => value,
      SeriesPlannedCountInvalid() => throw StateError(
        'planned count must be validated before parse-to-value',
      ),
    };
  }
}
