/// Session / chrome / prefetch state (Mihon ReaderActivity state layer).
///
/// Implementation remains under `view_models/` so Riverpod codegen paths stay
/// stable; import this barrel for new Shell/Viewer code.
library;

export 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
export 'package:hentai_library/features/reader/presentation/view_models/reader_chrome_notifier.dart';
export 'package:hentai_library/features/reader/presentation/view_models/reader_prefetch_notifier.dart';
export 'package:hentai_library/features/reader/presentation/view_models/read_session_providers.dart';
export 'package:hentai_library/features/reader/presentation/view_models/series_reader_provider.dart';
