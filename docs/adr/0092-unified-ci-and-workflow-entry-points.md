# ADR-0092: Unified CI and workflow entry points

## Status

Accepted. Supersedes the job topology and display-name convention in ADR-0018,
and the standalone agent-text job naming in ADR-0084. Test seams and the
requirement for dedicated contract verification remain unchanged.

## Context

PR checks mixed required source checks with a large package-acceptance matrix
triggered by integration-branch pushes. Release duplicated CI setup and selected
checks. Three separate manual packaging entry points made task selection noisy.

## Decision

Use one required check, `CI / Required`, which runs unconditionally after all CI
jobs and accepts only success for every dependency. Keep the existing Rust,
Dart, code-generation and agent-text verification scope. Combine Rust lint/tests
and Dart analyzer/DCL setup, and run workflow and acceptance harness contracts in
the dedicated contracts job. Release calls the same CI workflow.

Use six runnable entry points: CI, Nightly, Smoke, Acceptance, Build and Release.
Acceptance runs weekly or manually, never on a branch push or PR. Build selects
one or all of Android, Windows and iOS, backed by reusable platform workflows.
No installer check is silently converted into a source-only success.

Display names use `<purpose> / <operation>`, with matrix dimensions appended.
Job IDs use lowercase hyphenated names. Historical ADR topology remains a record
of the earlier system; current operation belongs in engineering guides.

## Consequences

The required-check count drops from five to one without dropping verification.
PRs still display the component jobs for diagnosis. Contracts and DCL failures
now consistently fail the aggregate. Native acceptance remains a separate
release-readiness signal and must be inspected before release.

When rolling out, push the new workflow before atomically replacing the old
required contexts with `CI / Required`, retaining strict up-to-date protection
and the GitHub Actions app binding. Do not remove required-check protection as
an intermediate step. A workflow-only revert must also restore matching remote
required contexts.
