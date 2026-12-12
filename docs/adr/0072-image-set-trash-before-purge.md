# ADR-0072: Image set trash → Image set purge (align with Comic lifecycle)

## Status

Accepted; Image set–granularity trash → purge remains in force. Artwork and Artwork-page trash → purge, and withdrawal of Image set image exclude, are defined by ADR-0079.

Implementation follow-up: the Artwork/page trash UI entry points deferred below were subsequently implemented under ADR-0079. They are present in the Image set detail page and trash section; this does not change the directory-set scope of this ADR.

## Context

ADR-0023 introduced a two-stage Comic trash → Comic purge lifecycle. Image set libraries need the same user-recoverable soft delete at **Image set** (directory set) granularity. Historical drafts contrasted this with **Image set image exclude** (ADR-0064); exclude is withdrawn by ADR-0079 in favour of Artwork / page trash.

Constraints:

- ADR-0071 conformance and Unclassified registration must remain orthogonal to trash.
- Library sync that still observes a trashed set on disk must update physical catalog fields without clearing `deleted_at` (no resurrection).
- Conservative sync when the set folder is gone may hard-delete the catalog row (existing `sets_delete` path).
- Delete / purge must not weaken path safety under the Library root (ADR-0012 spirit).
- Trash / restore / purge compete with Library sync and other writers; ADR-0026 `library_write_lock` applies.

## Decision

### Two-stage lifecycle

- User-driven removal of an Image set becomes **Image set trash** (see `GLOSSARY.md`): set `deleted_at`, hide from browse/search/read surfaces, retain Artworks (and their trash state), facets, metadata locks, and on-disk folder. Local and Remote libraries behave the same at the catalog layer.
- **Image set restore** clears `deleted_at` and restores visibility; Artwork / page trash state is unchanged.
- **Image set purge** applies only to trashed sets. Local purge validates paths, deletes the set directory on disk, then removes the catalog row (CASCADE children). Missing directories count as success; disk deletion failure leaves the row trashed. Remote purge removes records only. Never automatic.
- Per-image visibility inside a set is **Artwork trash** / **Artwork page trash** (ADR-0079), not exclude.

### Storage and visibility

- `image_sets.deleted_at` (nullable INTEGER epoch ms); non-null means trash. No separate trash table.
- Default browse, search, catalog query, cover targets, resource-analysis inventory/reconciliation, and Media check targets filter `deleted_at IS NULL`.
- **Read session** rejects opening a trashed `image_set_id`.

### Sync and observation

- Sync still discovers a trashed set when its folder remains on disk: upsert/keep paths update names/images but **preserve** `deleted_at` (writer does not touch `deleted_at` on update; plan carries forward prior value).
- When a complete observation shows the folder gone, `sets_delete` removes the row (same as today), including trashed rows.

### Concurrency

- Image set trash, restore, and purge acquire `library_write_lock` per ADR-0026 (trash/restore in one transaction; purge per-set like Comic purge).

### UI

- At acceptance, UI was out of scope (commands and FRB only); Artwork / page trash UI entry points were deferred (#679) and were later implemented under ADR-0079, as noted above.

## Consequences

### Positive

- Parity with Comic recoverable deletion at the correct Image set granularity.
- Set trash stays distinct from Artwork / page trash (ADR-0079); tests must guard regression.
- Sync non-resurrection matches ADR-0023 expectations.

### Negative

- Every Image set browse query must apply the trash predicate; centralized helpers reduce drift.
- Trashed Local sets keep disk usage until purge.

## References

- `GLOSSARY.md` — Image set trash / restore / purge
- ADR-0023 — Comic trash → purge (spirit)
- ADR-0026 — `library_write_lock`
- ADR-0064 — Historical workspace / exclude (superseded by ADR-0079 for product model)
- ADR-0071 — Conformance and Unclassified
- ADR-0079 — Artwork / page trash and withdrawal of exclude
