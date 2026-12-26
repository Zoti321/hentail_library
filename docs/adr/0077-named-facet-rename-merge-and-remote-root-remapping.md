# ADR-0077: Named facet rename/merge and Remote root remapping

## Status

Accepted. Facet rename/merge documents and tightens existing `named_facet` APIs; Remote remapping extends Local root continuity (ADR-0013 family / Local `update_local_library_root`).

The name-as-identity decision below is historical, superseded by [ADR-0096](0096-stable-metadata-chip-catalogs.md). Remote root remapping remains accepted.

## Context

Tag / Parody / Character remain name-keyed dictionary rows with Comic and Image set junctions. Rename/merge APIs already exist but renaming onto an existing dictionary name must not create duplicate junctions or leave orphan dictionary rows. Browse tag filters live in Flutter preferences as name strings; core cannot rewrite them, so catalog integrity is the authoritative guarantee.

Remote WebDAV libraries can change root URL prefix while relative Resource keys stay meaningful, but `update_remote_library` previously only rewrote `libraries.root_path` without rekeying Comics/Series—unlike Local root remapping.

## Decision

### Named facets

- Keep name-keyed dictionaries (do not introduce content-hash Tag identities).
- `rename_named_facet_name`: when the trimmed target name already exists and differs from the source, perform **merge** semantics (attachments move with dedupe; source dictionary row removed). Pure rename applies only when the target name is absent.
- `merge_named_facet_name` remains the explicit merge command. Both rewrite every owner junction (Comic and Image set) before deleting the source dictionary row. Author stable identity (ADR-0024) remains the reference for “rename ≠ new identity”; name facets approximate that by merge-on-collision rather than minting a second row.
- Search documents and Resource metadata writeback capture stay on the affected Comics. Client-stored browse facet name filters are best-effort; missing names simply stop matching.

### Remote root remapping

- Ship optional prefix remapping for Remote libraries: when the new WebDAV root is reachable with stored credentials, remap Comic/Series paths that strip-cleanly under the old normalized root onto the new root and rekey via the same Path migration helpers as Local (no weak-fingerprint auto-migration).
- URL roots use string prefix remapping (not filesystem `Path::strip_prefix`). Unreachable new roots update `root_path` without migration (aligned with unreadable Local roots).
- No half-implement: remapping is in this ADR and tested.

## Consequences

Dictionary cleanup cannot orphan Comic/Image set attachments. Remote root moves no longer force a full re-import when relative layout is preserved and the new root is reachable.
