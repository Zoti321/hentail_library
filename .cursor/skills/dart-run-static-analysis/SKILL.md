---
name: dart-run-static-analysis
description: Execute `dart analyze` to identify warnings and errors, and use `dart fix --apply` to automatically resolve mechanical lint issues. Use during development to ensure code quality and before committing changes.
metadata:
  model: models/gemini-3.1-pro-preview
  last_modified: Fri, 24 Apr 2026 15:09:34 GMT
---
# Analyzing and Fixing Dart Code

## Analysis Configuration

Configuration constraints: [analysis policy gate](../../../app/test/gate/analysis_policy_test.dart). File-wide suppression checks: [source suppression gate](../../../app/test/gate/source_suppression_policy_test.dart). Checked-in options live at [app/analysis_options.yaml](../../../app/analysis_options.yaml). Gate analysis is invoked via [run-gate.sh](../../../.github/scripts/run-gate.sh).

## Diagnostic Suppression

When a diagnostic (lint or warning) yields a false positive or applies to generated code, suppress it explicitly.

- **Line-level Suppression:** Add `// ignore: <diagnostic_code>` on the line directly above the offending code, or appended to the end of the offending line.
- **Pubspec Suppression:** Add `# ignore: <diagnostic_code>` above the offending line in `pubspec.yaml` files (e.g., `# ignore: sort_pub_dependencies`).

Do not introduce file-wide Riverpod or blanket lint suppressions in handwritten production/test code; the source-suppression gate rejects them.

## Workflow: Executing Static Analysis

1. Run `dart analyze` (or the Gate analysis job) on the changed package paths.
2. Review the diagnostic output.
3. Resolve reported errors manually or with `dart fix`.

## Workflow: Applying Automated Fixes

1. Preview with `dart fix --dry-run`.
2. Review proposed fixes against repository architecture gates.
3. Apply with `dart fix --apply`, then format and re-analyze.
