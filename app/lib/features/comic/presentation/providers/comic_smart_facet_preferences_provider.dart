import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic/domain/repositories/comic_smart_facet_preferences_repository.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<ComicSmartFacetPreferencesRepository>
comicSmartFacetPreferencesRepositoryProvider = requiredProvider(
  'comicSmartFacetPreferencesRepositoryProvider',
);
