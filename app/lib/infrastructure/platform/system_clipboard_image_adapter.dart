import 'dart:typed_data';

import 'package:eromi/shared/domain/clipboard_image_port.dart';
import 'package:super_clipboard/super_clipboard.dart';

class SystemClipboardImageAdapter implements ClipboardImagePort {
  const SystemClipboardImageAdapter();

  @override
  Future<void> writePng(Uint8List pngBytes) async {
    final SystemClipboard? clipboard = SystemClipboard.instance;
    if (clipboard == null) {
      throw const ImageClipboardUnsupported();
    }
    final DataWriterItem item = DataWriterItem()..add(Formats.png(pngBytes));
    await clipboard.write(<DataWriterItem>[item]);
  }
}
