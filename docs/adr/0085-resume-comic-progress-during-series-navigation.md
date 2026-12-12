# ADR-0085: Resume Comic progress during Series navigation

## Status

Accepted (2026-12-12)

## Context

ADR-0005 says a Comic reached through Series navigation starts at page 1, while opening a Comic from the catalog, detail or history resumes its Comic Reading history. The current Series-switch use case saves the outgoing Comic, closes its reader session and creates the target session with history resume enabled. The current application test also expects this behavior. This is a shipped behavior change relative to ADR-0005's original decision.

## Decision

- During a normal Series switch, persist the current Comic's page before closing it, then open the target Comic using that Comic's saved Reading history.
- Keep progress Comic-scoped. Do not introduce Series-level progress or restore the removed series_reading_histories table.
- Keep incognito behavior unchanged: do not read or write Reading history; the target Comic opens at page 1.
- Limit this change to Series switches. Explicit start-from-first-page entry behavior and other ADR-0005 rules remain unchanged.

## Consequences

### Positive

- Returning to a Comic through Series navigation resumes where that Comic was last read.
- Series navigation keeps the existing Comic-level history model.

### Negative

- Normal Series navigation no longer guarantees that every target starts at page 1.

## Relations

- Supersedes ADR-0005's target-volume page-1 rule for normal Series switches only.
- Refines ADR-0061's statement that Comic progress and Series-context rules from ADR-0005 remain unchanged.
