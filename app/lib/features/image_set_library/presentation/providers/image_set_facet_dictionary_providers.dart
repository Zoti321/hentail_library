import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facet_dictionary_port.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_revisions.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

final imageSetFacetDictionaryPortProvider =
    requiredProvider<ImageSetFacetDictionaryPort>(
      'imageSetFacetDictionaryPortProvider',
    );

final imageSetFacetDictionaryProvider = FutureProvider.autoDispose
    .family<List<String>, ImageSetNamedFacetKind>((
      Ref ref,
      ImageSetNamedFacetKind kind,
    ) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.dictionaryRevision,
        ),
      );
      return ref.watch(imageSetFacetDictionaryPortProvider).listAll(kind);
    });
