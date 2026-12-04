# Design-system development

ADR-0053 defines the complete visual/interaction system and its independent boundary. The only external entry is `app/lib/design-system/design_system.dart`; the root `design-system/` placeholder is not an implementation specification.

## Ownership and public API

The design system owns theme/tokens, layout/motion, keyboard/focus/accessibility, component state and complex input behavior. Components consume presentation data, image Widgets, loading/error flags and callbacks. They do not query repositories, read business providers, execute application navigation or consume application domain/ARB types. M3E widgets may be used directly without one wrapper per widget.

Product navigation, current-Library/flyout state, selection/reorder exclusion, domain pagination/metadata locks, file images/cache and application error mapping stay in `shared/ui` or their feature owner. Reader-specific chrome belongs to Reader. Judge ownership by responsibility, not by a Comic name or consumer count.

Consumers import `package:hentai_library/design-system/design_system.dart`. Each barrel export explicitly selects symbols with `show`; internal files use relative imports and do not import the barrel or re-export component chains. Keep application dependencies entirely inside the layer, including no dependency on core. The boundary scanner follows imports/exports/parts/conditional branches and third-party runtime declarations/source; missing files/packages fail rather than receiving a baseline exemption.

## Localization and host effects

Application ARB files in `app/l10n/` generate into `app/lib/l10n/` via `app/l10n.yaml`. Components use DesignSystemLocalizations for common English/Chinese text; hosts supply business messages. The application-owned date picker uses Flutter MaterialLocalizations and host delegates (ADR-0056). Legacy calendar primitives retain material_ui MaterialLocalizations through materialLocalizationsOf / MaterialUiLocalizationsScope.

Capture OverlayRouteScopeSnapshot synchronously at the call site to preserve theme, locale and delegates in root overlays. Window chrome consumes DesktopWindowActions callbacks; `infrastructure/window` performs native operations and `composition/window_composition` binds them for production/Widgetbook. A preview without a native host may disable window buttons.

## Snackbar placement

App feedback uses `showAppSnackbar` and the M3E surface in `AppSnackbarContent`. At window widths of 840 logical pixels and above, snackbars align to the bottom left of the shell content area and size to their message, capped at 560 logical pixels. The 560 cap and 16-pixel outer margin are project policy, not fixed M3 specification values. Compact and medium windows keep bottom-centered placement. `ShellContentLayout` owns a local ScaffoldMessenger and Scaffold so the snackbar follows the actual content area as the navigation rail changes width and sits above bottom navigation. Do not compute a rail offset at the call site or bypass this entry with `M3ESnackbar.show`. Reader boundary feedback keeps its canvas-local lifetime and uses the same adaptive surface.

The [M3 guidelines](https://m3.material.io/components/snackbar/guidelines) permit consistent bottom-left or bottom-center placement in wide layouts, recommend content-driven horizontal growth and a 40–60-character text measure, and require avoiding navigation and frequent interaction targets. In Widgetbook, use Snackbar / Adaptive shell placement to inspect short/long messages, rail expansion, and compact through extra-large viewports.

## Preview and verification

Run `cd app && flutter run -t widgetbook/main.dart`. Widgetbook is the Lab visual acceptance surface. For FacetMultiSelectField, exercise Loaded/Loading/Error/Empty, candidate updates while the overlay is open, retry, pinyin, smart hints, clear, keyboard/IME and focus. Verify the date picker in Chinese and English, compact modal and wide docked layouts, large text and reduced motion. Add languages through the host supportedLocales and GlobalMaterialLocalizations delegates; no calendar translation table is needed. The metadata field retains ISO yyyy-MM-dd text, normalizes accepted separators only on submit/blur, and displays a format hint. CalendarDatePickerSurface owns the selection draft; both docked and modal variants commit only on confirmation. Widgetbook DatePicker provides Docked, Modal and Modal input cases with en/zh/fr/ar locale controls. Keep docked width at 360 logical pixels on larger viewports; adapt placement and available height rather than scaling it with the breakpoint. Browser preview can encounter the application's existing dart:io image-adapter limitation; widget tests are not visual sign-off.

FacetMultiSelectField keeps matching selected candidates in catalog order and marks them with checkboxes. Clicking a candidate or pressing Tab toggles its selection and keeps input focus. Shift+Tab retains focus traversal. Enter submits free text unless the query is empty or the user navigated candidates with arrow keys; existing names are not added twice. Home/End retain text editing while entering a query before keyboard candidate navigation. Candidate labels use two lines with ellipsis, including smart recommendations. Menu placement and height account for keyboard insets and the available space around the field.

Hidden SpringReveal content must not accept keyboard focus, including reduced-motion rendering. Library flyout animation reuses its list subtree and builds library rows lazily. Scroll-to-top controls initialize from restored offsets, use localized semantics, and jump directly when reduced motion is enabled. Dense search fields use their allocated width and support unbounded horizontal parents. Chip fields remeasure wrapping after local layout changes. Reader progress labels grow for large text; empty and single-page sessions disable the slider while retaining a valid M3E range.

Use `test/support/pump_design_system_app.dart` for independent components, without application ARB, ProviderScope or domain models. Product adapters use `pumpLocalizedApp` / existing `pumpApp`. Run affected behavior tests plus `test/design-system/design_system_boundary_test.dart` and `design_system_dependency_policy_test.dart`; check host/composition behavior when bindings change. Regenerate l10n/build_runner only when their inputs change. Follow [gate.md](gate.md) for lint, formatting and manifest promotion. Keep run-specific counts, screenshots and migration results in the PR.
