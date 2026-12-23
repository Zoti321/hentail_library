# ADR-0090: Background Library sync plans

## Status

Accepted on 2026-12-15. Supersedes the plan generation lock scope in ADR-0026 and retains the candidate persistence boundary in ADR-0073.

## Context

Manual single-Library Comic sync previously held the Library write lock throughout discovery and repeated discovery after review. A large or remote Library could block unrelated writes while the user waited. A saved review must describe the inputs that will actually be committed.

## Decision

Use LibrarySyncPlanPort for manual incremental and deep scans of Local and Remote Comic libraries. Image set sync, sync-all, startup and interval scans continue to use direct sync. A Library sync plan has its own identity. A Library resource probe can supply cheap observations and a Library sync run can report apply progress. Neither owns the plan.

Rust shares an in-flight discovery for the same Library and ScanMode. A replacement or mode switch supersedes the previous identity for that Library because the modes share candidate rows. The process retains scan items and fingerprints for up to 30 minutes after generation. Dismissing the dialog keeps the job alive. Explicit cancellation, discard, sync start and successful apply release the matching artifact. Late completions and timers check identity.

Discovery and fingerprinting run outside the write seam. Refresh candidate rows in a short locked transaction. Persist candidate decisions independently and reproject them when reopening the same plan. A decision can therefore survive eviction without invalidating its own review. Unresolved pairs block apply. An empty review skips the write. A matched migration is a change even when it accounts for every addition and removal.

Track a per-Library catalog revision in SQLite, including single-Comic writes that can bypass the Library lock. Compare it before refreshing candidates and inside the apply transaction. Check membership, path, resource type, modification time and size before acquiring the apply lock. Commit from retained scan items using the existing merge and transaction path. Refuse a stale identity or changed observations and require regeneration.

## Consequences

The revision counter carries no discovery data. Process exit loses every reviewable artifact. Retained items use memory proportional to Library size, and revision triggers add work to catalog writes. Files with identical cheap observations may change undetected. Recomputing content digests on apply would forfeit the intended reuse. As with direct sync, the filesystem can change after the final check.
