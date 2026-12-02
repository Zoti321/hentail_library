# Domain distillation

Strategic map for what is distinctive versus commodity in this product. Vocabulary: [GLOSSARY](../../GLOSSARY.md). Module ownership and Shared Kernel placement: [shared-domain-ownership.md](shared-domain-ownership.md). Naming templates: [domain-naming.md](domain-naming.md). Collaboration seams: [cross-feature-collaboration.md](cross-feature-collaboration.md).

This guide does **not** change feature ownership, Gate import edges, or package layout. Distillation tier is not ownership.

## Domain Vision Statement

This product exists so a person can keep a trustworthy multi-Library catalog of Comics and Image sets (identity, sync reconciliation, path continuity, trash→purge) and read those works with Page image fidelity in a unified Read session. Catalog truth and Read fidelity are the two cores; everything else supports or is generic.

## Dual Core Domain

Catalog Core and Read Core are **co-equal**. Do not sacrifice Catalog invariants to simplify Reader work, or Page image fidelity to simplify catalog/browse work.

| Core | Distinctive focus |
|------|-------------------|
| Catalog Core | Multi-Library catalog truth: Comic / Series / Image set identity, sync reconciliation, Path migration, trash→purge, membership, Library write seam |
| Read Core | Unified Read session, page IO, **Page image fidelity** |

Rust `core/` (FRB) implements write semantics and Resource access for **both** cores. That package name is not the DDD Core Domain.

## Distillation map

| Tier | Features / packages | Role |
|------|---------------------|------|
| Catalog Core | `comic`, `series`, `image_set_library`, `comic_trash`, `comic_collection`, `library_admin` | Identity, sync, path migration, trash lifecycle, membership, Library write seam |
| Read Core | `reader` | Read session, page IO, Page image fidelity |
| Supporting | `comic_metadata`, `library_browse`, `home`, `reading_history`, `reading_stats`, `resource_metadata`, `resource_analysis`, `metadata_backup` | Facets, browse shell, Home assembly, history/stats, writeback, analysis, backup — necessary but not distinctive |
| Generic | `app_settings`, `bootstrap`, `app/lib/core`, design-system lane | Settings, routing host, pure-Dart utilities, UI kit — prefer thin wrap over inventing product invariants |
| Shared Kernel | `shared/domain` (pagination, age filter, membership/reading-context contracts, thumbnails, domain events) | Cross-context language; **not** a third Core Domain. Placement: [shared-domain-ownership.md](shared-domain-ownership.md), ADR-0035 |

```mermaid
flowchart TB
  subgraph catalogCore [Catalog_Core]
    comic
    series
    image_set_library
    comic_trash
    comic_collection
    library_admin
  end
  subgraph readCore [Read_Core]
    reader
  end
  subgraph supporting [Supporting]
    comic_metadata
    library_browse
    home
    reading_history
    reading_stats
    resource_metadata
    resource_analysis
    metadata_backup
  end
  subgraph generic [Generic]
    app_settings
    bootstrap
    dart_core["app_lib_core"]
    design_system["design_system"]
  end
  catalogCore --> supporting
  readCore --> supporting
  supporting --> generic
```

## Investment rules

- **Core**: deeper review; keep GLOSSARY and ADRs aligned; do not dilute invariants for convenience.
- **Supporting**: may simplify behind Core public APIs; must not redefine Catalog or Read truth.
- **Generic**: must not grow product domain rules; keep utilities and host wiring thin.
- **Shared Kernel**: remains shared vocabulary under ownership rules; consumer count alone does not promote a type into Core.

## `core/` packages are not Core Domain

| Path | Meaning |
|------|---------|
| Rust `core/` | Cargo workspace implementing catalog writes, sync, Resource access via FRB |
| Dart `app/lib/core/` | Product-independent pure Dart utilities (ADR-0052); Generic tier |

Neither path is the DDD Core Domain. Prefer “Catalog Core”, “Read Core”, or a feature owner name when discussing distillation. See [domain-naming.md](domain-naming.md).

## Structural refactor stance

**Do not restructure packages or features for Distillation alignment alone.** Feature ownership, public-only edges and the Catalog Shared Kernel already segregate Catalog and Read; this guide sets investment priority, not a move license. Mass moves that only mirror the Distillation table violate ADR-0035 trigger rules and “Ownership ≠ Distillation.”

Watch items (open a dedicated Epic only when a trigger fires — Supporting/Generic starts defining Catalog or Read truth, or ADR-0035 §4 applies):

1. **`library_admin` mix** — Sync / Path migration confirmation / Library form are Catalog Core; sidebar layout and some bulk-edit orchestration lean Supporting. Keep one owner unless change cadence and Gate edges clearly force a split.
2. **Trash dual track** — Comic trash in `comic_trash`; Image set / Artwork trash in `image_set_library`. Catalog-kind split, not duplication to merge.
3. **`app_settings` Generic host** — Preferences schema / migration / ReadingPreferences ACL stay Generic; treat Comic/Image set business rules landing here as pollution. Browse shell prefs `preferLibraryRootSeries` and `defaultLibraryDisplayTarget` already moved to `library_browse` (ADR-0081); remaining catalog-adjacent AppSetting fields (`healthyMode`, `smartFacetMatchEnabled`, probe hints) are still watch items.
4. **Shared Kernel relocation** — Only under ADR-0035 §4; Distillation is not a trigger.
5. **Rust `core/` dual implementation** — Fine for both cores; future crate splits need compile/test motives, not naming hygiene.
