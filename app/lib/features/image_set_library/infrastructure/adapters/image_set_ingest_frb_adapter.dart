import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/src/rust/api/image_set.dart' as image_set;
import 'package:hentai_library/src/rust/api/ingest.dart' as ingest;

class ImageSetIngestFrbAdapter implements ImageSetIngestPort {
  const ImageSetIngestFrbAdapter();

  static const Set<String> _archiveKinds = <String>{'zip', 'rar', 'sevenz'};

  @override
  Future<List<String>> listSourceArchives({required String libraryId}) =>
      guardFrb(
        () async =>
            (await image_set.listUnclassifiedResourcesFrb(libraryId: libraryId))
                .where((dto) => _archiveKinds.contains(dto.kind))
                .map((dto) => dto.relativePath)
                .toList(),
        fallbackMessage: '读取压缩包列表失败',
      );

  @override
  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  }) => guardFrb(
    () async => _session(
      await ingest.startImageSetIngestFrb(
        libraryId: libraryId,
        sourceRelativePath: sourceRelativePath,
        targetImageSetId: targetImageSetId,
      ),
    ),
    fallbackMessage: '开始导入失败',
  );

  @override
  Future<ImageSetIngestReport> run({
    required String libraryId,
    required String sessionId,
  }) => guardFrb(() async {
    final ingest.ImageSetIngestReportDto dto = await ingest
        .runImageSetIngestFrb(libraryId: libraryId, sessionId: sessionId);
    return ImageSetIngestReport(
      sessionId: dto.sessionId,
      lines: dto.lines
          .map(
            (ingest.ImageSetIngestReportLineDto line) =>
                ImageSetIngestReportLine(
                  name: line.name,
                  outcome: line.outcome,
                  imageSetImageId: line.imageSetImageId,
                ),
          )
          .toList(),
    );
  }, fallbackMessage: '运行导入失败');

  @override
  Future<ImageSetIngestSession> complete({
    required String libraryId,
    required String sessionId,
  }) => guardFrb(
    () async => _session(
      await ingest.completeImageSetIngestFrb(
        libraryId: libraryId,
        sessionId: sessionId,
      ),
    ),
    fallbackMessage: '标记导入完成失败',
  );

  @override
  Future<ImageSetIngestSession> retireSource({
    required String libraryId,
    required String sessionId,
    required bool confirm,
  }) => guardFrb(
    () async => _session(
      await ingest.retireImageSetIngestSourceFrb(
        libraryId: libraryId,
        sessionId: sessionId,
        confirm: confirm,
      ),
    ),
    fallbackMessage: '删除源压缩包失败',
  );

  @override
  Future<List<ImageSetIngestSession>> listOpenSessions({
    required String libraryId,
  }) => guardFrb(
    () async => (await ingest.listImageSetIngestSessionsFrb(
      libraryId: libraryId,
      state: 'in_progress',
    )).map(_session).toList(),
    fallbackMessage: '读取未完成导入失败',
  );

  @override
  Future<ImageSetIngestSession> cancel({
    required String libraryId,
    required String sessionId,
  }) => guardFrb(
    () async => _session(
      await ingest.cancelImageSetIngestFrb(
        libraryId: libraryId,
        sessionId: sessionId,
      ),
    ),
    fallbackMessage: '取消导入失败',
  );

  ImageSetIngestSession _session(ingest.ImageSetIngestSessionDto dto) =>
      ImageSetIngestSession(
        sessionId: dto.sessionId,
        libraryId: dto.libraryId,
        sourceRelativePath: dto.sourceRelativePath,
        targetImageSetId: dto.targetImageSetId,
        state: dto.state,
        sourceRetired: dto.sourceRetired,
      );
}
