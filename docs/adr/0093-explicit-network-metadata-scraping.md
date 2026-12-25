# ADR-0093: Explicit network metadata scraping

## Status

Accepted for planning. Extends ADR-0075 with a separate user operation. The local Metadata Provider contract remains unchanged.

## Context

Remote lookup discloses search terms, can return ambiguous matches and may produce conflicting values for one catalog entry. Running it during sync or Metadata refresh would couple local reads to network availability and bypass user control.

## Decision

Users explicitly request scraping for a Comic, a Series, a selection or a Library. Start with Bangumi. JM, E-Hentai and PicACG follow separately. Search by title or edited keywords, or resolve a source URL or ID. Require explicit initial selection and resolve ambiguities even when preview is disabled. Allow independent binding, rebinding and unlinking per source and target. Track the origin of applied values.

External catalogs are upstream of scraping. Each adapter translates its own vocabulary into optional proposals through an anti-corruption layer. The local catalog is upstream of scraping for target identity, supported edits, invariants and write contracts. Scraping consumes both contracts and submits proposed edits to the catalog. Only the catalog commits them. A remote work, gallery or chapter never determines local membership or identity. Reader activity remains independent.

Generate a dry run before applying changes. Show it by default. Users may skip future previews for that source and restore them in settings. Fill empty fields by default, allow replacing unlocked values or selecting individual fields, and always enforce locks and nonempty incoming values in Core. Batch runs expose progress, cancellation, failure details and retry.

Series own their descriptive metadata independently of members. Explicit propagation to members uses the same per-target protections. Preserve original titles and aliases and creator roles. Merge selected tags by default. Local cover overrides are reversible and leave Resource bytes intact. Record before and after values per batch for conflict-aware undo.

Only locally meaningful proposals cross the adapter boundary. Discard publishers, site scores and rating counts. Do not retain raw responses or add catch-all fields for unmapped data. External volume and chapter counts are reference information during matching and cannot set planned volume counts, membership or serialization status.

The catalog owns the global Tag dictionary and target associations. Source adapters offer candidate names and report incomplete results. Dictionary admission and merging are independent choices per source with per-run overrides. Default to existing dictionary names and additive merging. Follow ADR-0011 exact matching after trimming. Users can select an existing equivalent for this run. Creating a missing name requires explicit permission and an accepted association in the same transaction.

Users may skip tags, fill an empty set, append missing tags, reconcile one source or choose individual changes. Track contributions per association and source entry. Reconciliation preserves manual, legacy and other-source contributions. Partial or filtered results cannot justify removals. Removing associations requires explicit review even when previews are disabled. Undo restores eligible associations and contributions while retaining global dictionary entries.

Manual reading status belongs to the reader. A Comic can be marked read without reaching its last page or left on hold after completion. Neither action changes Finished comic statistics. Network scraping never reads or writes a user's collection status.

An approved plan fixes the proposed values, cover content, source identity and policy choices. Changing a choice invalidates the previous confirmation. Apply never fetches a replacement value. The catalog checks the affected data and locks inside the target transaction. A global change notification cannot prove that a particular edit is still valid. The application coordinates catalog changes, bindings, contributions, history and the operation result in that transaction. Retrying the same confirmed operation returns its committed result.

Completeness applies to individual groups of suggestions. Missing, filtered or unresolved candidates cannot establish that an earlier contribution disappeared. Supporting an existing association can itself be a reviewable change even when its visible name stays the same.

## Consequences

Source bindings and provenance require durable catalog state. A skipped preview saves interaction but still requires the same validation at apply time. A first batch may require many manual matches. Sync and Metadata refresh never initiate scraping. Cross-source precedence remains open.
