import 'package:eromi/features/image_set_library/domain/image_set_trash_counts.dart';
import 'package:eromi/features/image_set_library/domain/image_set_trash_port.dart';
import 'package:eromi/infrastructure/frb/frb_call_guard.dart';
import 'package:eromi/src/rust/api/image_set_trash.dart' as rust;

class ImageSetTrashFrbAdapter implements ImageSetTrashPort {
  const ImageSetTrashFrbAdapter();

  @override
  Future<TrashedImageSetCounts> countTrashed() {
    return guardFrb(() async {
      final rust.TrashedImageSetCountsFrbDto dto = await rust
          .countTrashedImageSetsFrb();
      return (
        total: dto.total.toInt(),
        local: dto.local.toInt(),
        remote: dto.remote.toInt(),
      );
    }, fallbackMessage: '汇总图集回收站失败');
  }
}
