# ADR-0064: Image set workspace and resource mutation

## Status

Accepted; managed-layout and root-archive mutation clauses superseded by ADR-0071; Image set workspace / Image set image exclude / Image set submission product model superseded by ADR-0079 (Artwork catalog). Image set resource mutation gate remains in force under ADR-0079.

## Context

Image set sync mirrors disk discovery into the catalog and once derived in-set order from path natural sort. Product needs user order, curated submissions, and optional disk mutation without inventing a second catalog kind or a cross-set “virtual Image set.” Comic Resource metadata embedding (ADR-0057) is the wrong gate: it embeds Comic metadata into Local Resources, not Image set file layout. ADR-0071 later removed managed layout and root-archive Image sets.

## Decision

1. Physical **Image set** boundaries follow the current discovery ADR (now ADR-0071). Logical management is an **Image set workspace** projection on that same set (no Workspace entity/ID).
2. Persist workspace **user order** and **Image set image exclude** on catalog rows. Default browse/Read use non-excluded members in user order. Sync reconciles existence only: it does not clear excludes, does not rewrite user order, and appends newly discovered images after existing order.
3. An **Image set submission** is an ordered membership subset inside one Image set (catalog-only). Members must be that set’s Image set images.
4. **Image set resource mutation** is a per Local Image set library opt-in, default off. Mutation off ⇒ add/remove are exclude/include only. Mutation on ⇒ directory sets may copy-in or delete **root loose** Image set image files on disk; no cross–Image set moves; archives are not mutated. **Image set managed layout** is withdrawn (ADR-0071).
5. Do not reuse Resource metadata embedding APIs or vocabulary for these gates.

## Consequences

- Catalog schema and list/reader paths must honor user order and exclude before UI work.
- Agents must not treat “virtual Image set” as a catalog kind or allow cross-set aggregation.

## References

- ADR-0071 (conformance layout; supersedes ADR-0062)
- ADR-0057 (Comic Resource metadata embedding — distinct)
- GLOSSARY: Image set workspace, Image set image exclude, Image set submission, Image set resource mutation
