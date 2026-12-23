# ADR-0079: Image set Artwork catalog and archive ingest

## Status

Accepted; supersedes ADR-0064 Image set workspace / Image set image exclude / Image set submission product model; extends ADR-0072 with Artwork and Artwork-page trash → purge; ADR-0071 physical layout unchanged

Implementation status: the Artwork schema and legacy workspace/exclude/submission storage migration are implemented. [`m20261129_000047_artworks`](../../core/crates/core/src/migration/m20261129_000047_artworks.rs) introduces Artwork tables; [`m20261130_000049_drop_image_set_submissions`](../../core/crates/core/src/migration/m20261130_000049_drop_image_set_submissions.rs) removes legacy submission/exclude storage, checked by [`legacy_submission_and_exclude_schema_is_dropped`](../../core/crates/core/tests/image_set_sync.rs). This records repository evidence, not external issue closure.

## Context

ADR-0064 modelled in-set curation as an **Image set workspace** (user order + **Image set image exclude**) plus optional **Image set submissions**. That dual visibility model (exclude vs trash) and optional membership do not match the product: Image set libraries should behave like a **local Pixiv**, where every root loose image belongs to exactly one **Artwork（作品）**, visibility is trash → restore → purge only, and Unclassified image archives become managed files only through an explicit ingest—not sync expansion.

ADR-0071 already fixed physical boundaries (first-level directories; root loose images only; archives stay Unclassified until promoted). ADR-0072 already defined Image set–granularity trash → purge. This ADR replaces the workspace/submission/exclude product concepts and adds Artwork-level catalog rules, facet rollup, and archive ingest.

## Decision

### Vocabulary

1. English domain term: **Artwork**. Chinese UI term: **作品**. Artwork replaces **Image set submission** as the catalog unit inside an Image set.
2. **Image set workspace** and **Image set image exclude** are withdrawn as product concepts. Do not revive them; there is no legacy exclude → trash migration story.
3. ADR-0071 layout remains: Image set = first-level subdirectory; Image set images = root loose images only; sync does not list archive members for cataloguing.

### Artwork catalog

4. Every Image set image belongs to **exactly one** Artwork. Removing a page from an Artwork immediately creates a new single-page Artwork (no orphans). Empty Artwork create is forbidden; Artworks are created from selected pages or by auto-catalog.
5. Title, external links (≤50, URL-format validation only), Artwork order, and in-Artwork page order live in the app index only. **Never rename user files on disk.**
6. Artwork facets: Tag / Parody / Character via shared dictionaries. **No Author on Artwork**; Author remains Image set–scoped.
7. **Auto-catalog** runs on discover/ingest of **unowned** images: default 1:1 Artworks; within one Image set, unowned basenames matching `^(?<id>\d+)_p(?<page>\d+)-(?<title>.+)$` group into one Artwork ordered by `page`. Default title: title segment if present, else `{id}`; single-page default = basename without extension. Conflicting title segments must not overwrite an existing Artwork title.
8. **Strategy A**: never regroup images that already belong to an Artwork.
9. Cover identity = first non-trashed page in page order. Multi-page chip eligibility = non-trashed page count > 1. Whole-set read construction = Artwork order × page order (skip trashed Artworks/pages). Persistent Artwork reading progress is out of scope.

### Visibility (no exclude)

10. Visibility for Artworks and pages is **trash → restore → purge** only (Artwork trash and Artwork page trash). Purge deletes disk files only when **Image set resource mutation** allows; otherwise the gate fails without silent disk delete.
11. Purging the last page removes the Artwork row; purging an Artwork purges its pages. When every page is in page-trash, hide the Artwork from default listings **without** auto Artwork-trash.
12. **Image set trash / restore / purge** (ADR-0072) stay at directory-set granularity. While an Image set is trashed, archive ingest is forbidden / in-progress sessions pause until restore. Set trash retains facet junctions; visibility filters govern counts.

### Facet rollup

13. Artwork Tag/Parody/Character junctions are the source of truth. Persist `image_set_{tags,parodies,characters}` as a **write-through aggregate cache** of non–Artwork-trashed Artworks, refreshed in the **same transaction** as Artwork facet writes.
14. User writes to Image set T/P/C are **read-only**; Author remains manually set-scoped.
15. Named-facet / dictionary **attachment_count** counts Artwork facet bindings per work (respect Image set trash visibility as elsewhere), not set-cache rows alone.

### Archive ingest

16. Explicit user action promotes an Unclassified image archive into a chosen Image set. **Sync must not** expand archives into Image set images.
17. Destination A: extract image members into the **target Image set directory root**, keeping member basenames. Skip non-images with report lines; do not fail the whole job solely due to skips.
18. Require a target Image set (library-root archives cannot ingest without choosing one; under-set archives may default to that set). Ingest writes require **Image set resource mutation**.
19. Session lifecycle: `in_progress` → user mark **complete** → `completed` → optional **source_retired**. Complete means user intent (full extraction not required). Reopen allowed while the archive remains. Delete-source only after complete + confirm.
20. Idempotency: same path + same content → `already_present`; same path + different content → skip + report; path owned by a trashed page → `blocked_by_trash` (no auto-restore). Page trash of extracted files does not block complete/delete-source; purge does not reopen/cancel the session.

### Image set resource mutation

21. Mutation remains the Local Image set library opt-in for copy-in and disk delete of root loose images (ADR-0064/0071 spirit). With exclude withdrawn, “mutation off” means catalog/API operations that would require disk write fail the gate—they are not reinterpreted as exclude/include.

### Addendum (2026-11-29, #679 grilling)

22. **Split / move facet copy**: when pages are split out or moved out, the newly created Artwork copies the source Artwork's Tag, Parody and Character bindings. The source Artwork keeps its own bindings. Merge keeps the union.
23. **Ingest cancel**: cancel takes effect at member boundaries; a file being written completes first. The session returns to `in_progress`; no `cancelled` state is added. Already-extracted files remain as ordinary Artwork pages; no rollback. Re-running yields `already_present` for files already written.

## Consequences

### Positive

- One membership model (Artwork) replaces optional submissions + exclude.
- Agents coding S1/S2 read current vocabulary without forking historical ADR bodies.
- Facet aggregates and attachment counts align with work-level editing.
- Archive promotion is explicit, idempotent, and orthogonal to sync.

### Negative

- At acceptance, any schema/API still exposing workspace/exclude/submission remained to be migrated in implementation tickets. That migration is now complete; see the implementation-status note above. Documentation alone cannot remove persisted rows.
- Call sites that assumed set-level T/P/C user writes become read-only against the rollup cache.

## References

- Supersedes product model in ADR-0064 (workspace / exclude / submission)
- Extends ADR-0072 (Artwork / page trash → purge); set-granularity trash unchanged
- ADR-0071 (physical layout and Unclassified; unchanged)
- Parent issue #678; children #680 (docs), #681 (S1), #682 (S2); UI entry points #679
- GLOSSARY: Artwork, Artwork trash / restore / purge, Artwork page trash, Image set archive ingest, Image set facet rollup
