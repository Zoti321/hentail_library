import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/home/domain/home_probe_library.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

/// 当前库列表投影。composition 从 library_admin 映射，home 不直接读库模块。
final Provider<List<HomeProbeLibrary>> homeProbeLibrariesProvider =
    requiredProvider('homeProbeLibrariesProvider');

/// 库扫描是否进行中。扫描结束（true → false）后首页重新探测。
final Provider<bool> homeProbeScanRunningProvider = requiredProvider(
  'homeProbeScanRunningProvider',
);
