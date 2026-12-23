---
name: dart-add-unit-test
description: Write and organize unit tests for functions, methods, and classes using `package:test`. Use when creating new logic or fixing bugs to ensure code remains correct and regression-free.
metadata:
  model: models/gemini-3.1-pro-preview
  last_modified: Mon, 03 Aug 2026 21:51:24 GMT
---
# Testing Dart and Flutter Applications

## Structuring Test Files

Organize test files to mirror the `lib` directory structure to maintain predictability.

* Place all test code within the `test` directory at the root of the package.
* If writing integration tests, place them in an `integration_test` directory at the root of the package.

For this app package, Gate selection is owned by [the hard manifest](../../../app/test/gate/manifest.txt) and [run-gate.sh](../../../.github/scripts/run-gate.sh). Dependencies already live in [app/pubspec.yaml](../../../app/pubspec.yaml).

## Writing Tests

* If testing code that relies on dependency injection, use the repository's existing test doubles and shared harnesses; do not add a mocking package for a single test.

`group` / `test` / `expect` / `setUp` semantics are SDK; follow current `package:test` / `flutter_test` docs.

## Test Implementation Workflow

Follow this sequential workflow when implementing new test suites. Copy the checklist to track your progress.

### Task Progress
- [ ] 1. Create the test file in the `test/` directory, ensuring the `_test.dart` suffix.
- [ ] 4. Initialize shared resources or mocks using `setUp()`.
- [ ] 5. Write `test()` cases grouped by functionality using `group()`.
- [ ] 6. Execute the test suite using the appropriate CLI command.
- [ ] 7. **Feedback Loop**: Run test -> Review stack trace for failures -> Fix implementation or assertions -> Re-run until passing.

Use the executable [update-check use-case tests](../../../app/test/features/app_settings/application/check_app_update_use_case_test.dart) for asynchronous results, injected dependencies, call counts, delayed completion and failure propagation. They run through [the hard manifest](../../../app/test/gate/manifest.txt) without a generated mocking package.
