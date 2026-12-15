import 'package:hentai_library/features/publication_date_recognition/domain/recognition.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

PublicationRecognitionGateway createPublicationRecognitionGateway(
  DomainEventPublisher events,
) => FrbPublicationRecognitionGateway(
  OfflineOcrEngine(),
  onApplied: (_) => events.publish(const ComicMetadataPersisted()),
);
