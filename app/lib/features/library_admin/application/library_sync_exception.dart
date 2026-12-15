import 'package:hentai_library/shared/application/errors/app_exception.dart';

/// Library sync 进度流报告的失败，保留面向用户的错误与原始原因。
class LibrarySyncException extends AppException {
  LibrarySyncException(super.message, {super.cause, super.stackTrace});
}

/// A silent run already reported this failure through LibraryScanShellFeedback.
class ReportedSyncFailure extends LibrarySyncException {
  ReportedSyncFailure(super.message);
}

bool isStaleSyncPlan(String message) => message.contains('sync_plan_stale');
