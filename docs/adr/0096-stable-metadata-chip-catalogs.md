# ADR-0096: Stable metadata chip catalogs

## Status

Accepted. Supersedes the name-as-identity decision for Tag, Parody and Character in ADR-0077. Remote root remapping remains unchanged.

## Context

Names cannot distinguish equal labels in different user-defined classifications or survive a rename as persisted references. Author already has its own identity and must not become a generic tag. Existing editors, scanning, backups and dictionary imports still call the named-facet APIs during the staged rollout in #742.

## Decision

- ChipCatalog and MetadataChip have database-allocated stable IDs. Each chip belongs to exactly one non-nested catalog. Trimmed exact names are unique within that catalog; aliases belong to a chip and are not alternative identities. Author, the closed Language field and Series retain their existing owners.
- Character, Parody and Tag are immutable built-in semantics with editable display configuration. A built-in catalog cannot be deleted or merged away. Custom catalogs can merge into any other catalog. Single selection constrains Comic and Artwork associations, not the Image set union of several Artworks.
- Canonical ID-keyed dictionaries and associations replace the old storage. SQL compatibility views and write-through triggers retain old named APIs without a second independent dictionary. Pure legacy rename preserves the chip ID; collision merge keeps the destination ID and preserves aliases. Old persisted names can be resolved within their original built-in semantic.
- Migration copies unused dictionary entries, retained trash associations and category locks in one explicit SQLite transaction. It rebuilds the Image set union and search documents. Migration failure rolls back and can be retried. Downgrade requires restoring the pre-upgrade database snapshot; the migration does not pretend it can represent custom catalogs in the historical schema.
- Move, merge and delete expose read-only impact previews. Commit recomputes constraints inside its transaction, requires explicit confirmation for destructive impact, retains destination IDs, combines aliases, requires description and single-selection conflict decisions, and carries lock protection to the destination category.
- The new selection contract carries initial per-Comic values and final sparse drafts. Omitted fields remain unchanged; submitted empty lists or strings clear their field. Core derives both preview and commit, rejects stale or cross-Library selections, commits the whole batch atomically and locks only fields with a net change. The existing best-effort bulk endpoint retains its historical behavior for compatibility.
- FRB transports the new contract in a versioned JSON envelope. Flutter owns typed projections and local draft interaction; Core owns validation, transactions, search maintenance and commit notifications. A separate mutable Flutter dictionary is not introduced.

## Consequences

Stable references survive rename and non-colliding moves. Merge responses identify retired IDs so subsequent clients can refresh filters. Existing name-based client preferences still require the separate #747 migration; this ADR does not claim that migration or the later dynamic UI, external-source contribution system and backup format are complete.

The compatibility views deliberately retain the historical SQL names while callers transition. Consumers must use the public APIs rather than relying on those names being physical tables. Snapshot rollback loses post-upgrade changes and should be chosen before editing upgraded data.
