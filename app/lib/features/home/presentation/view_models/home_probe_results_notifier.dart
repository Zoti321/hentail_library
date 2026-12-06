import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_probe_results_notifier.g.dart';

typedef HomeProbeResultEntry = ({
  LibraryProbeResult result,
  String displayName,
});

@Riverpod(keepAlive: true)
class HomeProbeResults extends _$HomeProbeResults {
  @override
  Map<String, HomeProbeResultEntry> build() => <String, HomeProbeResultEntry>{};

  void upsert(LibraryProbeResult result, {required String displayName}) {
    state = <String, HomeProbeResultEntry>{
      ...state,
      result.libraryId: (result: result, displayName: displayName),
    };
  }

  void clear() {
    state = <String, HomeProbeResultEntry>{};
  }
}
