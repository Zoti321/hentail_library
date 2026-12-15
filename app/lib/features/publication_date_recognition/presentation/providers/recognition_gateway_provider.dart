import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/recognition.dart';

final publicationRecognitionGatewayProvider =
    Provider<PublicationRecognitionGateway>(
      (ref) => throw UnimplementedError(
        'Publication recognition requires a host gateway',
      ),
    );
