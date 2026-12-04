import 'dart:typed_data';

/// Read-only, non-persistent cover preview, including not-yet-imported resources.
typedef SyncPlanCoverPreview = Future<Uint8List?> Function({
  required String libraryId,
  required String comicId,
  required String path,
});
