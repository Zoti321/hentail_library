import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/shared/application/contracts/cover_commands.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<ComicCoverSetCommand> setComicCoverFromPageCommandProvider =
    requiredProvider('setComicCoverFromPageCommandProvider');
final Provider<SeriesCoverSetCommand> setSeriesCoverFromPageCommandProvider =
    requiredProvider('setSeriesCoverFromPageCommandProvider');
