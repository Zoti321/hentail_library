import 'package:eromi/shared/domain/models/enums.dart';

/// Intent 层：只表达「用户想看什么」，不处理数据源订阅与派生计算。
class LibraryQueryIntent {
  LibraryQueryIntent({
    this.libraryId,
    this.comicKeyword = '',
    this.seriesKeyword = '',
    this.displayTarget = LibraryDisplayTarget.comics,
  });

  final String? libraryId;

  /// Comics Tab 浏览关键词（标题或标签模糊；会话级，不落盘）。
  final String comicKeyword;

  /// Series Tab 浏览关键词（系列名或成员标签模糊；会话级，不落盘）。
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
      libraryId: libraryId,
      comicKeyword: comicKeyword ?? this.comicKeyword,
      seriesKeyword: seriesKeyword ?? this.seriesKeyword,
      displayTarget: displayTarget ?? this.displayTarget,
    );
  }
}
