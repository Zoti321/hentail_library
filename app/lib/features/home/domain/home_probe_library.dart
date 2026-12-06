/// 首页空闲探测看到的库快照。不依赖 library_admin 的 Library 记录。
class HomeProbeLibrary {
  const HomeProbeLibrary({
    required this.libraryId,
    required this.displayName,
    required this.comicCatalog,
  });

  final String libraryId;
  final String displayName;

  /// Comic 目录库才探测；图集库跳过。
  final bool comicCatalog;
}
