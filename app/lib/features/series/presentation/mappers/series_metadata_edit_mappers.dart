import 'package:eromi/features/series/presentation/patterns/metadata_edit/series_metadata_edit_draft.dart';
import 'package:eromi/features/series/domain/series.dart';
import 'package:eromi/features/series/domain/value_objects/series_metadata_form.dart';

SeriesMetadataEditDraft seriesMetadataDraftFromSeries(Series series) {
  final SeriesMetadataForm form = SeriesMetadataForm.fromSeries(series);
  return SeriesMetadataEditDraft(
    name: form.name,
    serializationStatus: form.serializationStatus,
    totalCountText: form.totalCountText,
  );
}
