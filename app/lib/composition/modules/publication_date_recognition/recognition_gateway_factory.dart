import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/shared/application/logging/app_log.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_bus_providers.dart';

FrbPublicationRecognitionGateway createPublicationRecognitionGateway(Ref ref) {
  final events = ref.read(domainEventBusProvider);
  final engine = OfflineOcrEngine();
  final gateway = FrbPublicationRecognitionGateway(engine, events: events);
  ref.onDispose(() {
    unawaited(
      gateway.dispose().catchError((Object error, StackTrace stack) {
        logError(
          AppLog.dataRepo('publicationOcr'),
          'OCR disposal failed',
          error,
          stack,
        );
      }),
    );
  });
  return gateway;
}
