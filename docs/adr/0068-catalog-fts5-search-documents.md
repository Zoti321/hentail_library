# ADR-0068: Catalog FTS5 search documents

## Status

Accepted

## Context

Library browse keyword used SQL `LIKE` on title (and briefly title-or-tag). That path does not scale, cannot index author/tag/character/parody/description together, and cannot return hit snippets or zero-hit relaxations. Metadata-expression search and pinyin-assisted facet UI remain separate tracks (GLOSSARY). Browse must keep facet AND, user sort/group/pagination, and `fetch*BrowsePage` (ADR-0036).

## Decision

- Maintain one **search document** per Comic and per Series in SQLite (`comic_search_doc` / `series_search_doc`) with FTS5 virtual tables (`tokenize='trigram'`).
- Comic fields: title, authors, tags, characters, parodies, description. Series fields: name, aggregated member authors/tags/characters/parodies, folder path text.
- Update documents in the **same write transaction** as sync upsert/delete, comic metadata writes, and series name updates; migration backfills existing rows.
- Browse `query` filters via FTS `MATCH` candidate ids AND typed facet predicates; catalog sort is unchanged (not BM25-ranked by default).
- Keyword tokens split on `+` / `,` are OR-combined in the MATCH expression.
- Browse page DTOs may carry FTS `snippet` markers and zero-hit `SearchRelaxSuggestion` (replace query / clear facets / light dictionary edit-distance).
- Do **not** route library browse through standalone `search_by_keyword*` or `search_by_tag_expression*` APIs; do **not** put pinyin into FTS.

## Consequences

### Positive

- Multi-field recall with CJK-friendly trigram indexing; incremental maintenance aligned with rust-write-semantics.
- Snippets and relaxations improve empty/narrow search UX without a separate search page.

### Negative

- Extra storage and write amplification on metadata/sync paths.
- Tag names containing `+` / `,` are split as query delimiters.
- Trigram indexes are larger than exact-token indexes; facet filters still do the precise typed matching.
