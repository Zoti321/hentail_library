import 'dart:typed_data';

typedef CatalogTarget = ({String id, bool series});
typedef CatalogData = Map<String, Object?>;

abstract interface class CatalogRepository {
  Future<CatalogData> read(CatalogTarget target);
  Future<Uint8List?> cover(CatalogTarget target);
  Future<void> save(
    CatalogTarget target,
    String version,
    CatalogData patch,
    Uint8List? cover,
  );
}
