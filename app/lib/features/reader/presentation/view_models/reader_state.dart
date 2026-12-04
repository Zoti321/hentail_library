/// Reader-internal session, chrome, prefetch and Series state exports.
///
/// Keep state under `view_models/` (ADR-0017). Cross-feature consumers use the
/// Reader public API.
library;

export 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
export 'package:hentai_library/features/reader/presentation/view_models/reader_chrome_notifier.dart';
export 'package:hentai_library/features/reader/presentation/view_models/reader_prefetch_notifier.dart';
export 'package:hentai_library/features/reader/presentation/view_models/read_session_providers.dart';
export 'package:hentai_library/features/reader/presentation/view_models/series_reader_provider.dart';
