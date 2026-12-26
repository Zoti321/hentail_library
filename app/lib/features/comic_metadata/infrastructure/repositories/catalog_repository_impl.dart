import 'dart:convert';
import 'dart:typed_data';

import 'package:eromi/features/comic_metadata/domain/catalog_repository.dart';
import 'package:eromi/infrastructure/frb/frb_call_guard.dart';
import 'package:eromi/src/rust/api/catalog.dart' as rust;

class CatalogRepositoryImpl implements CatalogRepository {
  @override
  Future<CatalogData> read(CatalogTarget target) async => jsonDecode(
    await guardFrb(
      () => rust.readCatalogProfileFrb(id: target.id, series: target.series),
      fallbackMessage: '读取本地资料失败',
    ),
  ) as CatalogData;
  @override
  Future<Uint8List?> cover(CatalogTarget target) => guardFrb(
    () => rust.readCatalogCoverFrb(id: target.id, series: target.series),
    fallbackMessage: '读取封面失败',
  );
  @override
  Future<void> save(
    CatalogTarget target,
    String version,
    CatalogData patch,
    Uint8List? cover,
  ) => guardFrb(
    () => rust.saveCatalogProfileFrb(
      id: target.id,
      series: target.series,
      version: version,
      patch: jsonEncode(patch),
      cover: cover,
    ),
    fallbackMessage: '保存本地资料失败',
  );
}
