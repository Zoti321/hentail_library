import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/metadata_backup/domain/metadata_backup_repository.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<MetadataBackupRepository> metadataBackupRepositoryProvider =
    requiredProvider('metadataBackupRepositoryProvider');
