import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_metadata/application/tag_dictionary_download_gateway.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<TagDictionaryDownloadGateway>
tagDictionaryDownloadGatewayProvider = requiredProvider(
  'tagDictionaryDownloadGatewayProvider',
);
