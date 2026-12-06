# ADR-0075: Metadata Provider port (embedded / sidecar / user import)

## Status

Accepted. Extends ADR-0007/0057 read paths; does not change Resource metadata embedding writeback lifecycle.

## Context

Comic metadata interchange already has in-core format Adapters (ComicInfo, EPUB package metadata, PDF XMP, plus the versioned application extension) and merges through Metadata field locks. Those Adapters are not replaceable at a Provider port: sidecar files beside a Resource and user-supplied envelopes cannot feed the same scan-merge path without inventing a parallel pipeline. Network scraping remains out of scope.

## Decision

Introduce a **Metadata Provider** anti-corruption port that yields portable `MetadataSnapshot` values only (no locks, identities, Series management, or reading state). Concrete Providers:

1. **Embedded** — existing Resource format Adapters (unchanged codecs).
2. **Sidecar** — for non-directory file Resources, a sibling `{stem}.ComicInfo.xml` (case-insensitive name match via `ResourceAccess::list`). Directory Resources keep root `ComicInfo.xml` as embedded.
3. **User import** — caller-supplied ComicInfo XML or a version-1 application extension JSON envelope, parsed through the same port.

**Precedence on Library sync / Metadata refresh:** when a sidecar is present and valid, its snapshot overlays embedded scan metadata before catalog merge. When absent, behavior matches today. Physical fields (`path`, `page_count`, `resource_*`) still come from Resource parse.

**Fail closed:** malformed or unsupported-version sidecar/import envelopes return an error and leave the catalog (including Metadata field locks) unchanged. Do not partially apply fields. Embedded parse keeps its existing tolerant fallbacks; only Provider envelopes are strict.

**Merge:** Provider snapshots become scan values and merge through ADR-0007 nonempty scan-merge / field locks. User import does not force-lock (unlike Metadata backup import).

**Write capability matrix:** Resource metadata embedding write support remains an explicit per-`resource_type` capability. RAR/CBR stay `Unsupported` writers (see engineering RAR feasibility note); unsupported is never reported as successful writeback. No network scraper SPI or EhTag auto-tag hooks.

## Consequences

Operators can ship metadata beside archives they cannot safely rewrite, and can apply a local envelope under the same lock rules as refresh. A broken sidecar fails that Resource's parse/refresh instead of silently ignoring the file. Sync I/O gains one parent directory list when scanning file Resources. Network scrapers stay deferred.