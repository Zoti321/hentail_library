# ADR-0078: Series scan sources remain name-only

## Status

Accepted. Clarifies ADR-0007 Series field scan-source contract; does not change Comic Metadata Provider (ADR-0075) or Folder series identity.

## Context

Issue [#670](https://github.com/Zoti321/hentail_library/issues/670) asked whether Series fields beyond `name` should gain scan/sidecar sources so unlock-and-refresh can rewrite serialization facts. Today only the folder basename feeds `name` under Metadata field locks; `serialization_status` and `total_count` (planned volumes) have `has_scan_source() == false`, and Series refresh never merges them from disk.

Inventing a Series folder sidecar, aggregating member ComicInfo `Count`/`Status`, or caching directory parse artifacts would expand the Metadata Provider surface beyond Comic portable snapshots (ADR-0075) without a reliable local Resource that owns Series editorial state. Network scraping remains deferred (#677).

## Decision

1. **Folder series identity** stays `folder_path` within a Library. The only Series **scan source** remains the folder basename → unlocked `name` merge (ADR-0007 / `merge_series_name`).
2. **`serialization_status` and `total_count`** remain user editorial facts: no declared scan source, no Series sidecar SPI, no member-ComicInfo consensus write into Series rows. Unlock-and-refresh continues to refresh member Comics and may update unlocked `name` from the folder; it does **not** rewrite status or planned volumes from disk.
3. **`SeriesMetaField::has_scan_source`** stays true only for `Name`, pinned by `scan_sources_match_adr_0007` (contract cited with this ADR).
4. **No directory auxiliary tables** in this decision: parse-time folder caches are out of scope unless a later ticket proves a concrete need.

## Consequences

Operators cannot expect unlock + Series refresh to fill serialization status or planned volumes from sidecar/providers. Product work for Needs metadata stays on the Comic analysis/browse queue. A future Series local envelope would need a superseding ADR and an explicit Provider contract separate from Comic `MetadataSnapshot`.

## References

- ADR-0007 — Metadata field locks (Series name-only scan clause)
- ADR-0075 — Metadata Provider port (Comic snapshots only)
- `GLOSSARY.md` — Series metadata, Metadata field lock, Metadata refresh
- [#670](https://github.com/Zoti321/hentail_library/issues/670); deferred scrape [#677](https://github.com/Zoti321/hentail_library/issues/677)
