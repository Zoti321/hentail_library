import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/home/domain/home_probe_library.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_providers.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:riverpod/misc.dart' show Override;

/// 把 library_admin 的库列表和扫描状态投影成 home 探测输入。
List<Override> homeProbeOverrides() => <Override>[
  homeProbeLibrariesProvider.overrideWith((Ref ref) {
    final List<LocalLibrary> libraries =
        ref.watch(librariesStateProvider).asData?.value.libraries ??
        const <LocalLibrary>[];
    return <HomeProbeLibrary>[
      for (final LocalLibrary library in libraries)
        HomeProbeLibrary(
          libraryId: library.libraryId,
          displayName: localLibraryDisplayName(library),
          comicCatalog: isComicLibrary(library),
        ),
    ];
  }),
  homeProbeScanRunningProvider.overrideWith(
    (Ref ref) => ref.watch(libraryScanRunningStateProvider),
  ),
];
