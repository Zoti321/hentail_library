import 'package:hentai_library/features/series/domain/series.dart';

/// Series 计划总卷数文本解析规约（纯逻辑）。
///
/// [SeriesMetadataForm.validate] 与 [Series.metadataDiffAgainst] 只消费本规约，
/// 不再各自 `int.parse` / 散落范围判断。
abstract final class SeriesPlannedCountSpecification {
  SeriesPlannedCountSpecification._();

  /// 解析已规范化（或未规范化）的原始文本；空白视为未设置。
  static SeriesPlannedCountParse parse(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const SeriesPlannedCountAbsent();
    }
    final int? parsed = int.tryParse(trimmed);
    if (parsed == null || parsed <= 0) {
      return const SeriesPlannedCountInvalid();
    }
    if (parsed > maxSeriesTotalCount) {
      return const SeriesPlannedCountInvalid(exceedsMax: true);
    }
    return SeriesPlannedCountValue(parsed);
  }

  /// 字段级错误文案；[SeriesPlannedCountAbsent] / [SeriesPlannedCountValue] 为 null。
  static String? errorMessage(SeriesPlannedCountParse result) {
    return switch (result) {
      SeriesPlannedCountAbsent() || SeriesPlannedCountValue() => null,
      SeriesPlannedCountInvalid(:final exceedsMax) => exceedsMax
          ? '漫画总数不能超过 $maxSeriesTotalCount'
          : '漫画总数须为正整数，留空表示不设置',
    };
  }
}

sealed class SeriesPlannedCountParse {
  const SeriesPlannedCountParse();
}

final class SeriesPlannedCountAbsent extends SeriesPlannedCountParse {
  const SeriesPlannedCountAbsent();
}

final class SeriesPlannedCountInvalid extends SeriesPlannedCountParse {
  const SeriesPlannedCountInvalid({this.exceedsMax = false});

  final bool exceedsMax;
}

final class SeriesPlannedCountValue extends SeriesPlannedCountParse {
  const SeriesPlannedCountValue(this.value);

  final int value;
}
