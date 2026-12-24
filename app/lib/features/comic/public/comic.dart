/// 跨模块 Comic 实体（真源 @ `features/comic/domain/comic.dart`，ADR-0041）。
library;

export 'package:eromi/features/comic/domain/comic.dart';
export 'package:eromi/features/comic/domain/value_objects/comic_metadata.dart';
export 'package:eromi/features/comic/domain/value_objects/comic_resource_info.dart';

export 'package:eromi/features/comic/domain/value_objects/resource_fingerprint.dart';
export 'package:eromi/features/comic/domain/resource_verification.dart';
