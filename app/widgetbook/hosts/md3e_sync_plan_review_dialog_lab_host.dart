import 'package:flutter/material.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/features/library_admin/presentation/views/sync_plan/sync_plan_review_dialog.dart';

import '../preview/md3e_sync_plan_review_preview_data.dart';

/// Lab / Widgetbook：同步计划审阅对话框；配对决策为内存 no-op，不写 FRB。
class SyncPlanReviewDialogLabHost extends StatelessWidget {
  const SyncPlanReviewDialogLabHost({super.key, this.initialPlan});

  final LibrarySyncCandidatePlan? initialPlan;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SyncPlanReviewDialog(
        initialPlan:
            initialPlan ?? SyncPlanReviewPreviewData.ambiguousPendingPlan(),
        onConfirmPair:
            ({
              required String fromComicId,
              required String toComicId,
            }) async {},
        onRejectPair:
            ({
              required String fromComicId,
              required String toComicId,
            }) async {},
      ),
    );
  }
}