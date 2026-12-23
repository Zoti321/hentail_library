---
name: flutter-add-widget-test
description: Implement a component-level test using `WidgetTester` to verify UI rendering and user interactions (tapping, scrolling, entering text). Use when validating that a specific widget displays correct data and responds to events as expected.
metadata:
  model: models/gemini-3.1-pro-preview
  last_modified: Tue, 21 Apr 2026 21:15:41 GMT
---
# Writing Flutter Widget Tests

`flutter_test` is already a dependency in [app/pubspec.yaml](../../../app/pubspec.yaml). Put tests under `app/test/` with a `_test.dart` suffix and select them through [the hard manifest](../../../app/test/gate/manifest.txt) when they belong on the Gate path. Mirror patterns from an existing suite such as [library_form_dialog_test.dart](../../../app/test/features/library_admin/presentation/views/library/library_form_dialog_test.dart).

SDK `testWidgets` / `Finder` / `Matcher` / `pump` details stay in Flutter docs; do not restate them here.

## Feedback

Run the focused test file, read failing matchers, fix production or test code, and re-run until green.
