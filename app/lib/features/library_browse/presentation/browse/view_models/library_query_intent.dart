import 'package:hentai_library/shared/domain/models/enums.dart';

/// Intent 层：只表达「用户想看什么」，不处理数据源订阅与派生计算。
class LibraryQueryIntent {
  LibraryQueryIntent({
    this.comicKeyword = '',
    this.seriesKeyword = '',
    this.displayTarget = LibraryDisplayTarget.comics,
  });

  /// Comics Tab 标题关键词（会话级，不落盘）。
  final String comicKeyword;

  /// Series Tab 名称关键词（会话级，不落盘）。
  final String seriesKeyword;

  final LibraryDisplayTarget displayTarget;

  /// 当前 Tab 的关键词。
  String get activeKeyword => switch (displayTarget) {
    LibraryDisplayTarget.comics => comicKeyword,
    LibraryDisplayTarget.series => seriesKeyword,
  };

  LibraryQueryIntent copyWith({
    String? comicKeyword,
    String? seriesKeyword,
    LibraryDisplayTarget? displayTarget,
  }) {
    return LibraryQueryIntent(
      comicKeyword: comicKeyword ?? this.comicKeyword,
      seriesKeyword: seriesKeyword ?? this.seriesKeyword,
      displayTarget: displayTarget ?? this.displayTarget,
    );
  }
}
