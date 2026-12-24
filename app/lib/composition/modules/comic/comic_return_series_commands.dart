import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic/presentation/view_models/comic_detail_return_series_notifier.dart';
import 'package:eromi/shared/application/contracts/comic_return_series_commands.dart';

RememberComicReturnSeriesCommand createRememberComicReturnSeriesCommand(
  Ref ref,
) =>
    (id) => ref.read(comicDetailReturnSeriesProvider.notifier).remember(id);
ClearComicReturnSeriesCommand createClearComicReturnSeriesCommand(Ref ref) =>
    () => ref.read(comicDetailReturnSeriesProvider.notifier).clear();
