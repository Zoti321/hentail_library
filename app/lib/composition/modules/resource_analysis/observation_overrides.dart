import 'package:hentai_library/features/resource_analysis/infrastructure/observation_frb_gateway.dart';
import 'package:hentai_library/features/resource_analysis/public/providers.dart';
import 'package:riverpod/misc.dart' show Override;

List<Override> observationOverrides() => [
  observationGatewayProvider.overrideWithValue(ObservationFrbGateway()),
];
