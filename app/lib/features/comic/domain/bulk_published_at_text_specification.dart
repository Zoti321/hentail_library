/// 批量元数据草稿中的发布日文本解析规约。
abstract final class BulkPublishedAtTextSpecification {
  BulkPublishedAtTextSpecification._();

  static BulkPublishedAtTextParse parse(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const BulkPublishedAtTextAbsent();
    }
    final DateTime? value = DateTime.tryParse(trimmed);
    if (value == null) {
      return const BulkPublishedAtTextInvalid();
    }
    return BulkPublishedAtTextValue(value);
  }
}

sealed class BulkPublishedAtTextParse {
  const BulkPublishedAtTextParse();
}

final class BulkPublishedAtTextAbsent extends BulkPublishedAtTextParse {
  const BulkPublishedAtTextAbsent();
}

final class BulkPublishedAtTextInvalid extends BulkPublishedAtTextParse {
  const BulkPublishedAtTextInvalid();
}

final class BulkPublishedAtTextValue extends BulkPublishedAtTextParse {
  const BulkPublishedAtTextValue(this.value);

  final DateTime value;
}
