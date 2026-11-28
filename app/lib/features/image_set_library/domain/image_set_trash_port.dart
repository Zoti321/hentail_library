import 'package:hentai_library/features/image_set_library/domain/image_set_trash_counts.dart';

/// Read-only Image set trash counts for Media composition (no purge ownership).
abstract class ImageSetTrashPort {
  Future<TrashedImageSetCounts> countTrashed();
}
