import 'package:eromi/features/reader/infrastructure/mappers/reader_frb_mapper.dart';
import 'package:eromi/infrastructure/frb/resource_type_frb_wire.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/features/reader/domain/native_reader_port.dart';
import 'package:eromi/features/library_admin/public/remote_library_credentials_port.dart';
import 'package:eromi/src/rust/api/init.dart';
import 'package:eromi/src/rust/api/reader.dart' as rust;

/// [NativeReaderPort] 委托 Rust 阅读会话 open/close/clear。
class NativeReaderFrbAdapter implements NativeReaderPort {
  const NativeReaderFrbAdapter({required this._remoteCredentials});

  final RemoteLibraryCredentialsPort _remoteCredentials;

  @override
  Future<void> openComic(ReaderComicRef comic) async {
    await _remoteCredentials.pushStoredRemoteCredentialsToRust();
    try {
      await rust.openReaderFrb(
        comicId: comic.comicId,
        path: comic.path,
        resourceType: mapResourceType(comic.resourceType),
      );
    } on HentaiErrorDto catch (error) {
      throwReaderException(error, path: comic.path, comicId: comic.comicId);
    }
  }

  @override
  Future<void> closeComic(String comicId) async {
    await rust.closeReaderFrb(comicId: comicId);
  }

  @override
  Future<void> clear() async {
    rust.clearReaderSessionsFrb();
  }
}
