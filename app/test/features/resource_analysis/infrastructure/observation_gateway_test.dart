import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:test/test.dart';

class FakeObservationGateway implements ObservationGateway {
  FakeObservationGateway({this.rows = const [], this.summary});

  final List<MediaObservation> rows;
  final MediaCheckSummary? summary;

  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async {
    return summary ??
        MediaCheckSummary(libraryId: libraryId, checkedCount: rows.length, lastCheckedAt: 1);
  }

  @override
  Future<List<MediaObservation>> query({required bool showR18, String? libraryId}) async {
    return rows
        .where((row) => libraryId == null || row.libraryId == libraryId)
        .toList(growable: false);
  }
}

void main() {
  test('fake gateway returns cache without touching FRB', () async {
    final gateway = FakeObservationGateway(
      rows: [
        MediaObservation(
          resourceKey: 'comic:abc',
          libraryId: 'lib',
          resourceKind: 'comic',
          accessibility: MediaObservationAccessibility.accessible,
          lastCheckedAt: 42,
          comicId: 'abc',
        ),
      ],
    );
    final rows = await gateway.query(showR18: true, libraryId: 'lib');
    expect(rows, hasLength(1));
    expect(rows.single.lastCheckedAt, 42);
  });
}