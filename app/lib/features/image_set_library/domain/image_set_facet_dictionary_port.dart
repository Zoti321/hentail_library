import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';

/// Image set 表单 facet 字典读取端口（实现在 infrastructure gateway）。
abstract class ImageSetFacetDictionaryPort {
  Future<List<String>> listAll(ImageSetNamedFacetKind kind);
}
