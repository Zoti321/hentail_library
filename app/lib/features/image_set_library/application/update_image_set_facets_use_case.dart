import 'package:eromi/features/image_set_library/domain/image_set_facets_patch.dart';
import 'package:eromi/features/image_set_library/domain/image_set_repository.dart';
import 'package:eromi/shared/domain/events/events.dart';

class UpdateImageSetFacetsUseCase {
  const UpdateImageSetFacetsUseCase(this._repository, this._events);

  final ImageSetRepository _repository;
  final DomainEventPublisher _events;

  Future<void> call(String imageSetId, ImageSetFacetsPatch patch) async {
    await _repository.updateFacets(imageSetId, patch);
    _events.publish(
      ComicMetadataPersisted(
        tagsWritten: false,
        authorsWritten: patch.authors != null,
        parodiesWritten: false,
        charactersWritten: false,
      ),
    );
  }
}
