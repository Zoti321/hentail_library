import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_trash/presentation/view_models/comic_trash_actions.dart';
import 'package:eromi/shared/application/contracts/trash_comics_command.dart';

TrashComicsCommand createTrashComicsCommand(Ref ref) =>
    (ids) => ref.read(comicTrashActionsProvider.notifier).trash(ids);
