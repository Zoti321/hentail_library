/// Consumes a one-shot post-open page jump (1-based).
///
/// Open authority remains `OpenedReadSession.resumePageIndex`. Call once per
/// session/comic; remount or mode switch must not re-apply the same token.
int? takePendingPageJump({
  required int? pendingJumpPageOneBased,
  required bool alreadyConsumed,
}) {
  if (alreadyConsumed || pendingJumpPageOneBased == null) {
    return null;
  }
  return pendingJumpPageOneBased;
}
