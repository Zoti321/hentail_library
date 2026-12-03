# ADR-0081: Library browse shell preferences ownership

## Status

Accepted（2026-12-02）

## Context

`preferLibraryRootSeries` and `defaultLibraryDisplayTarget` are Library browse shell preferences, but they lived on Generic `AppSetting` after earlier absorption (prefer-root historically used SharedPreferences key `library_prefer_library_root_series`). Browse notifiers imported `app_settings` public only for these fields, conflicting with Distillation (Generic must not hold Supporting product prefs) and with [cross-feature-collaboration.md](../engineering/cross-feature-collaboration.md) (“browse preference values … live under `library_browse/domain/browse`”).

ADR-0046 already partitioned **reading** preferences via ACL while keeping primitives in `AppSetting`. For these two browse shell fields, owner SharedPreferences (same lane as filter prefs) is preferred over another AppSetting bag-of-bits ACL: storage already exists under browse, and removing the fields shrinks Generic surface.

## Decision

1. **Owner**: `library_browse` owns `LibraryBrowseShellPreferences`, repository load/field-save APIs, SharedPreferences keys, settings tiles, and one-time migration.
2. **Storage keys**: Prefer-root reuses `library_prefer_library_root_series`. Default display target uses `library_default_display_target` (`comics` / `series`).
3. **Migration**: Browse adapter parses `app_setting_json` without importing `app_settings`, extracts the two fields when browse keys are absent, strips them from the aggregate JSON, and does not invent disk defaults when sources are missing.
4. **AppSetting**: Remove the two fields; bump schema to **7**; `migrateAppSettingJson` strips leftover keys. Remove app_settings migration that absorbed prefer-root into AppSetting.
5. **Settings UI**: Owner sections composed in bootstrap (`interface` + prefer-root under `libraryBrowse`), mirroring ADR-0046 §6. `app_settings ↛ library_browse` remains.
6. **Out of scope** (completed by ADR-0082): `smartFacetMatchEnabled`, `healthyMode`, `libraryResourceProbeHintsEnabled` stayed on `AppSetting` for this slice.

## Consequences

### Positive

- Browse shell prefs no longer require `library_browse → app_settings` for these fields.
- Distillation Generic tier stops owning two Supporting preferences.
- Migration is idempotent and testable without Freezed AppSetting involvement.

### Negative

- Two persistence homes for “settings-looking” toggles until remaining catalog prefs leave AppSetting.
- Bare `SettingsPage` without `sectionsBuilder` no longer shows Default library display target (composition root required), same as reading sections.

## Relations

- ADR-0016 (SharedPreferences for app / browse prefs)
- ADR-0042 (Series contracts; prefer-root consumption)
- ADR-0046 (settings section composition; reading ACL pattern)
- [domain-distillation.md](../engineering/domain-distillation.md) watch item 3
