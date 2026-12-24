# Design-system development

ADR-0053 defines the complete visual/interaction system and its independent boundary. The only external entry is `app/lib/design-system/design_system.dart`; the root `design-system/` placeholder is not an implementation specification.

## Ownership and public API

The design system owns theme/tokens, layout/motion, keyboard/focus/accessibility, component state and complex input behavior. Components consume presentation data, image Widgets, loading/error flags and callbacks. They do not query repositories, read business providers, execute application navigation or consume application domain/ARB types. M3E widgets may be used directly without one wrapper per widget.

Product navigation, current-Library/flyout state, selection/reorder exclusion, domain pagination/metadata locks, file images/cache and application error mapping stay in `shared/ui` or their feature owner. Reader-specific chrome belongs to Reader. Judge ownership by responsibility, not by a Comic name or consumer count.

The public entry and dependency contract are executable in `app/test/design-system/design_system_boundary_test.dart` and `design_system_dependency_policy_test.dart`; update those tests when the boundary changes. Consumers use `package:eromi/design-system/design_system.dart`.

## Localization and host effects

Application ARB files in `app/l10n/` generate into `app/lib/l10n/` via `app/l10n.yaml`. Components use DesignSystemLocalizations for common English/Chinese text; hosts supply business messages. The application-owned date picker uses Flutter MaterialLocalizations and host delegates (ADR-0056). Legacy calendar primitives retain material_ui MaterialLocalizations through materialLocalizationsOf / MaterialUiLocalizationsScope.

Capture OverlayRouteScopeSnapshot synchronously at the call site to preserve theme, locale and delegates in root overlays. Window chrome consumes DesktopWindowActions callbacks; `infrastructure/window` performs native operations and `composition/window_composition` binds them for production/Widgetbook. A preview without a native host may disable window buttons.

## Snackbar placement

Snackbar placement, width caps, insets, bottom-navigation clearance and replacement/expiry behavior are executable in `app/test/design-system/components/feedback/app_snackbar_test.dart`; keep the entrypoint and test together when policy changes.

The [M3 guidelines](https://m3.material.io/components/snackbar/guidelines) permit consistent bottom-left or bottom-center placement in wide layouts, recommend content-driven horizontal growth and a 40–60-character text measure, and require avoiding navigation and frequent interaction targets. In Widgetbook, use Snackbar / Adaptive shell placement to inspect short/long messages, rail expansion, and compact through extra-large viewports.

## Preview and verification

Run `cd app && flutter run -t widgetbook/main.dart`. Widgetbook is the Lab visual acceptance surface. For FacetMultiSelectField, exercise Loaded/Loading/Error/Empty, candidate updates while the overlay is open, retry, pinyin, smart hints, clear, keyboard/IME and focus. Verify the date picker in Chinese and English, compact modal and wide docked layouts, large text and reduced motion. Add languages through the host supportedLocales and GlobalMaterialLocalizations delegates; no calendar translation table is needed. The metadata field retains ISO yyyy-MM-dd text, normalizes accepted separators only on submit/blur, and displays a format hint. CalendarDatePickerSurface owns the selection draft; both docked and modal variants commit only on confirmation. Widgetbook DatePicker provides Docked, Modal and Modal input cases with en/zh/fr/ar locale controls. Keep docked width at 360 logical pixels on larger viewports; adapt placement and available height rather than scaling it with the breakpoint. Browser preview can encounter the application's existing dart:io image-adapter limitation; widget tests are not visual sign-off.

FacetMultiSelectField keeps matching selected candidates in catalog order and marks them with checkboxes. Clicking a candidate or pressing Tab toggles its selection and keeps input focus. Shift+Tab retains focus traversal. Enter submits free text unless the query is empty or the user navigated candidates with arrow keys; existing names are not added twice. Home/End retain text editing while entering a query before keyboard candidate navigation. Candidate labels use two lines with ellipsis, including smart recommendations. Menu placement and height account for keyboard insets and the available space around the field.

Hidden SpringReveal content must not accept keyboard focus, including reduced-motion rendering. Library flyout animation reuses its list subtree and builds library rows lazily. Scroll-to-top controls initialize from restored offsets, use localized semantics, and jump directly when reduced motion is enabled. Dense search fields use their allocated width and support unbounded horizontal parents. Chip fields remeasure wrapping after local layout changes. Reader progress labels grow for large text; empty and single-page sessions disable the slider while retaining a valid M3E range.

Use `test/support/pump_design_system_app.dart` for independent components and `pumpLocalizedApp` / `pumpApp` for product adapters. The hard manifest includes `test/design-system`; boundary and dependency checks are the executable source of truth. Keep visual acceptance and migration evidence in the PR.

## Desktop explanations and search

Use AppIconButton for labeled icon actions and AppTooltip for explanations. On desktop they route to DesktopHoverLabel; mobile keeps its established tooltip/long-press behavior. Avoid adding a second implicit tooltip around either adapter. Window controls expose accessible names without explanation overlays. Only truncated titles need an overflow explanation; retain selectable detail titles.

A desktop explanation waits 1000 ms on each target, remains stationary, uses the active theme and text scale, and permits crossing into the label to read it. One explanation is active per window overlay. Escape closes it before the underlying dialog; clicks and scrolling dismiss it without consuming the original action. Target replacement, route/window inactivity and focus loss clear pending and visible labels. Use the Widgetbook Desktop interactions / Explanations and adaptive search preview for edge positioning, keyboard focus, long text and resizing.

PageSearchShortcut belongs around the active page, with its existing search FocusNode. It considers Ctrl+F (Cmd+F on macOS) after local handlers and protects modal routes and IME composition. AppDenseSearchBar measures its localized count at the current text scale and moves the count below the input when necessary; parents must allow its height to grow. Resizing must retain input text, selection and focus.
