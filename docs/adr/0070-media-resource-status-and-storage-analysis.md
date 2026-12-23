# ADR-0070: Media page composition and Resource status and storage analysis

## Status

Accepted. Supersedes ADR-0058’s Media page scope. ADR-0057 (Resource metadata embedding) and ADR-0023 (Comic trash) ownership unchanged.

## Context

ADR-0058 made the Media page a Local Comic metadata-embedding dashboard. Users need a management overview that shows resource status/storage, embedding status, and Comic trash summary together, without Media absorbing writeback execution or Comic purge rules. Keeping the product label “Media” while naming the internal module after embedding alone would keep the wrong ownership story.

## Decision

1. **Media page** is a user-facing overview composition: layout and navigation into other modules’ public surfaces. It is not the owner of writeback execution, Comic purge rules, or Library management.
2. Flutter feature module slug **`resource_analysis`** (`app/lib/features/resource_analysis/`) is **Resource status and storage analysis**. The product label remains Media. The module owns Inventory, Probing, Storage Accounting, and Reconciliation as a query-side read model, and assembles the Media page from those capabilities plus other features’ public APIs.
3. **External composition only**: `resource_metadata` public APIs for embedding status/settings/ops; `comic_trash` public APIs for trash count summary and trash-page/cleanup entry. Purge rules and embedding executor semantics stay with those owners (ADR-0057 / ADR-0023).
4. **Analysis scope (v1)**: Local Comic, Remote Comic, and Local Image set libraries. Apply Healthy mode and Comic trash exclusion to analysis visibility so counts match the rest of the app.
5. **Probing / Media observation**: Observation-only checks with classified failures (path missing, permission denied, Library root unreachable). Persist results in a module-owned Media observation cache with `last_checked_at`. Opening Media reads the cache; only an explicit Check refreshes it. Media observation is **not** a Library resource snapshot (ADR-0021); sync snapshot updates do not imply a Media check.
6. **Storage**: Report **Resource total size** (deduplicated known observed bytes; unknowns excluded and surfaced). Do **not** claim exact disk usage when hard links, sparse files, or allocation blocks are unaccounted for.
7. **Reconciliation**: Report-only (missing Resource, changed observation, etc.). No Media-driven catalog mutation, orphan deletion, reparse, or purge.
8. **Navigation**: `/media` leaves shell NavigationRail/Bar with empty selection (not Home). Media is not added as a NavigationRail destination in v1.

## Considered Options

- **Keep Media as embedding-only dashboard (ADR-0058)**: Rejected; users need status/storage and trash summary in one overview without duplicating other modules.
- **Umbrella Media module owning writeback and trash rules**: Rejected; violates ADR-0034 ownership and ADR-0057/0023 boundaries.
- **Reuse `library_resource_snapshots` as Media last-checked**: Rejected; sync success must not be mistaken for an explicit Media check.

## Consequences

### Positive

- One owner for analysis + Media overview assembly without absorbing foreign domains.
- Clear vocabulary: Media page vs Resource status and storage analysis vs Media observation vs Library resource snapshot.

### Negative

- At ADR acceptance, the physical rename from `features/media/` and follow-on public-surface work were assigned to implementation tickets. The current Flutter module and its public surfaces are implemented under `app/lib/features/resource_analysis/`.
- Overview quality depends on stable public contracts from `resource_metadata` and `comic_trash`.

## References

- Parent [#652](https://github.com/Zoti321/hentail_library/issues/652); domain ticket [#653](https://github.com/Zoti321/hentail_library/issues/653).
- ADR-0058 (historical Media metadata dashboard scope).
- ADR-0057, ADR-0023, ADR-0021, ADR-0034.
- `GLOSSARY.md` — Media page, Resource status and storage analysis, Resource total size, Media observation.
