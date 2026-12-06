import 'package:flutter/widgets.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 首页告警「扫描此库」CTA；由 composition 注入，避免 home → library_admin 硬依赖。
typedef HomeScanLibraryCommand = Future<void> Function(
  BuildContext context,
  String libraryId,
);

final Provider<HomeScanLibraryCommand> homeScanLibraryCommandProvider =
    requiredProvider('homeScanLibraryCommandProvider');
