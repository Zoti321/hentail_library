---
name: dart-collect-coverage
description: Collect coverage using the coverage packge and create an LCOV report
metadata:
  model: models/gemini-3.1-pro-preview
  last_modified: Fri, 24 Apr 2026 15:14:32 GMT
---
# Implementing Dart and Flutter Test Coverage

## Coverage Directives

Exclude specific lines, blocks, or entire files from coverage metrics using inline comments. Pass the `--check-ignore` flag during formatting to enforce these directives.

- Ignore a single line: `// coverage:ignore-line`
- Ignore a block of code: `// coverage:ignore-start` and `// coverage:ignore-end`
- Ignore an entire file: `// coverage:ignore-file`

## Collecting coverage in this repository

Do not add a separate `coverage` package workflow. Nightly Dart coverage runs `flutter test --coverage` and uploads `app/coverage/lcov.info` via [nightly.yml](../../../.github/workflows/nightly.yml). Prefer that path; use package `coverage` scripts only when debugging VM-service collection outside CI.
