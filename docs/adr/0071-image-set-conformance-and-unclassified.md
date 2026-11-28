# ADR-0071: Image set conformance layout and Unclassified resources

## Status

Accepted; supersedes ADR-0062

> Renumbered from the gallery-library draft that briefly shared the ADR-0068 slot with Catalog FTS5 (ADR-0068 remains FTS5 on `integration/UIUX`).

## Context

ADR-0062 treated nested directories and archives under a directory Image set as carriers of catalogued images, and treated Library-root archives as Image sets. Product now needs a single normative layout for conformance recognition: every first-level subdirectory is an Image set; only root loose images under that set are catalogued; everything else that the Image set library cares about is registered as deferred **Unclassified resource**, not folded into the set catalog or ignored silently.

## Decision

1. An **Image set** is every first-level subdirectory of the Image set library root, including empty trees.
2. An **Image set image** is only a loose image file directly under that subdirectory (set root). Nested directory images and archive members are not Image set images.
3. An **Unclassified resource** is a persisted, library-scoped observation of a loose image or an image archive file (zip/rar/7z and cbz/cbr/cb7 aliases) that is not an Image set image. Archives are registered as whole files; members are not expanded during sync. Epub and PDF are out of scope and ignored. When the path lies under an Image set directory, the row may record that set’s id without becoming catalog membership.
4. Library-root loose images and Library-root image archives are Unclassified resources, not Image sets and not ignored.
5. Image set sync still uses conservative deletion. It no longer lists archive members for cataloguing. Complete observation that removes a first-level directory deletes that Image set; empty set catalogs remain while the directory exists.
6. **Image set managed layout** is removed. **Image set resource mutation** remains for directory sets and only copies or deletes root loose images.

## Consequences

- Next successful sync demotes prior nested and archive-member catalog rows and root-archive Image sets; eligible paths reappear as Unclassified resources.
- Catalog filters and APIs that assumed root-archive sets or nested carriers are breaking removals.
- Unclassified management UI is deferred; persistence and sync registration ship first.
- Public read surfaces: `list_unclassified_resources`, `summarize_unclassified_resources` (total / root / under-set), `LibraryHomeStatDto.unclassified_count`, and inventory rows with `resource_kind = unclassified`. Healthy mode does not filter Unclassified rows (no content rating).

## References

- Supersedes ADR-0062
- Revises ADR-0064 (managed layout / root-archive mutation premises)
- GLOSSARY: Image set, Image set image, Image set sync, Unclassified resource
