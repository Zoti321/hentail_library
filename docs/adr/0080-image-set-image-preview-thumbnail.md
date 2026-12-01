# ADR-0080: Image set image preview thumbnail

## Status

Accepted; extends ADR-0067 (catalog cover); leaves ADR-0060/0065 Read fidelity unchanged

## Context

ADR-0067 persisted one catalog cover JPEG per Image set for library cards and detail headers. Artwork tiles on the Image set detail grid and page cells on the Artwork detail grid still called `load_image_set_page_bytes`, transferring and decoding full-resolution sources for every visible preview. That cost dominates browse of large sets. Catalog Cover contract already defines long-edge ≤512 JPEG, fingerprint invalidation, and projection-only needs checks.

## Decision

1. Persist one **preview thumbnail** JPEG per Image set image in `image_set_image_thumbnails` (BLOB, long edge ≤512, quality aligned with Comic / Image set catalog covers), keyed by `image_set_image_id`, cascade-deleted with the image row.
2. Invalidate when carrier fingerprint (`source_modified_ms` / `source_size`) changes.
3. `ensure` / `find` / `needs_generation` live in the Image set owner (`image_set/image_thumb.rs`) with a dedicated queue (not Comic `ThumbnailQueue`, not the set-cover queue). Post-sync enqueues missing/stale image thumbs at low priority.
4. Flutter Artwork tiles and Artwork page grids consume preview thumb bytes (session LRU). Read sessions continue to use page-bytes.
5. Fingerprint / needs-generation reads use column projection only and never `SELECT` the thumbnail BLOB.
6. Path migration remaps thumb rows when Image set image ids rewrite.

## Consequences

### Positive

- Detail gallery previews match Catalog Cover I/O and decode cost (`kCatalogImageFilterQuality`).
- Artwork cover and page cells share one thumb per image id.

### Negative

- Additional SQLite BLOB storage per catalogued image; first open of a cold grid may wait on ensure while the low-priority backlog catches up.

## References

- ADR-0067 (Image set catalog cover)
- ADR-0060 / ADR-0065 (Read page fidelity)
- GLOSSARY: Image set, Image set image, Artwork
