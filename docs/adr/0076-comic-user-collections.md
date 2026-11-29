# ADR-0076: Comic user collections (catalog-only)

## Status

Accepted.

## Context

Comics are organized by Folder series and Named metadata facets. Users need curated, ordered Comic lists inside one Library without reshaping disk folders. Image set Artworks (ADR-0079; historically submissions under ADR-0064) are the closest catalog-only membership pattern, but they are scoped to one Image set, not a Comic library.

## Decision

Add **Comic user collections**: catalog-only ordered memberships of Comics within a single Library.

- Not a new Catalog kind and not disk folders. No cross-Library writable merged collections.
- Tables: `comic_collections` (`collection_id`, `library_id`, `name`) and `comic_collection_members` (`collection_id`, `comic_id`, `sort_order`) with cascade on collection delete and on Comic delete/purge.
- Members must belong to the same Library. Trashed Comics may remain as members until purged (browse queries can hide trash).
- Membership is keyed by `comic_id`. Eligible Path migration rekeys members with other Comic children. Sync does **not** clear membership merely because folder layout changed; unverified renames that become delete+insert still drop the old `comic_id` (and thus membership) per ADR-0054/0055.
- Public list/create/rename/delete and member add/remove/reorder APIs mirror catalog-only membership patterns used for Image set Artworks for U5 entry points.

## Consequences

Browse/detail can query collections without inventing cross-kind virtual albums. Agents must not treat collections as Series or disk folders.