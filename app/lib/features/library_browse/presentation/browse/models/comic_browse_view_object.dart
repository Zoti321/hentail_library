/// 库页漫画 Tab 卡面用只读投影（与 owner repository 签名内的 record 形状镜像）。
typedef ComicBrowseViewObject = ({
  String comicId,
  String title,
  int pageCount,
  String path,
  List<String> tagNames,
  String? groupChipName,
  String? searchSnippet,
});
