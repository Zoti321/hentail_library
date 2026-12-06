# ADR-0082: Remaining AppSetting catalog-adjacent preferences ownership

## Status

Accepted（2026-12-03）

## Context

ADR-0081 moved Library browse shell prefs (`preferLibraryRootSeries`, `defaultLibraryDisplayTarget`) out of Generic `AppSetting`. Three catalog-adjacent toggles remained on `AppSetting` as Distillation watch items:

- `smartFacetMatchEnabled` — Comic metadata Smart facet match (historically comic SharedPreferences key `smart_facet_match_enabled`, absorbed by ADR-0046)
- `healthyMode` — application-wide hide-r18 browse policy (orthogonal to Tab `LibraryAgeRestrictionFilter`)
- `libraryResourceProbeHintsEnabled` — Home probe hint gate (ADR-0021; never auto Library sync)

Keeping them on Generic `AppSetting` forced `comic` / `resource_analysis` / `home` to import `app_settings` solely for owner business switches, and left Distillation watch item 3 open.

## Decision

1. **`comic` owns `ComicSmartFacetPreferences`**: restore historical key `smart_facet_match_enabled` (default `true`). One-time migration extracts from `app_setting_json` when the owner key is absent, then strips `smartFacetMatchEnabled`. Remove AppSetting reverse-absorption of the legacy key.
2. **`library_browse` owns `AgeBrowsingPreferences`**: new key `library_healthy_mode` (default `false`). Do **not** fold into `LibraryBrowseShellPreferences`. Healthy mode stays orthogonal to Tab age-restriction filters; this slice does not conjoin them into query assembly.
3. **`home` owns `HomeProbePreferences`**: new key `home_library_resource_probe_hints_enabled` (default `false`). Orthogonal to alert-dismiss storage.
4. **Migration rules** (all three, mirroring ADR-0081): parse `app_setting_json` without importing `app_settings`; extract only when owner key absent; always strip owner field from aggregate; do not invent disk defaults.
5. **`AppSetting`**: remove the three fields; bump schema to **8**; `migrateAppSettingJson` strips leftover keys. Drop `putIfAbsent` for probe hints.
6. **Settings UI**: owner tiles composed in bootstrap under `SettingsCategory.libraryBrowse` (Smart facet → Healthy → prefer-root → probe hints). `app_settings ↛ {comic, library_browse, home}` remains; Gate forbids `home` as well.
7. Completes ADR-0081 §6 out-of-scope list.

## Consequences

### Positive

- Distillation Generic tier no longer holds these Supporting/Catalog-adjacent preferences.
- Owner features no longer depend on `app_settings` for these toggles.
- Migration is idempotent and testable without Freezed `AppSetting` involvement.

### Negative

- Bare `SettingsPage` without `sectionsBuilder` no longer shows the three tiles (same composition-root requirement as reading / browse shell).
- Healthy mode product copy still mentions Library/search/history while runtime wiring remains settings + Media analysis (pre-existing gap; out of scope).

## Relations

- ADR-0016 (SharedPreferences for app / browse prefs)
- ADR-0046 (reading ACL; Smart facet absorption — reversed here for that field)
- ADR-0081 (browse shell prefs ownership; §6 completed)
- [domain-distillation.md](../engineering/domain-distillation.md) watch item 3
