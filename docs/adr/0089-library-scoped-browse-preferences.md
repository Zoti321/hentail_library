# ADR-0089: Library browse preferences are keyed by Library ID

## Status

Accepted 2026-12-15. Relates to ADR-0081 and ADR-0086.

## Context

A shared filter can hide content when a user switches collections. People also choose different page sizes, grouping and sort orders for different catalogs. These choices belong to the person browsing in an App data profile. They have no effect on scanning or the identity of a Library.

## Decision

Keep Library browse preferences in Dart SharedPreferences. Each owner scopes its existing fields by stable Library ID. Comics and Series have separate filters, grouping, sort order and page sizes. Image set catalog queries have their own fields. Changing a display name or moving a root preserves these preferences.

Seed missing fields for every existing Library of the corresponding catalog kind from the first complete library list. Resolve earlier formats before copying. Retire each owner's shared keys after copying succeeds, even when there are no Libraries of that kind. New Libraries start with product defaults. Delete the scoped entries and discard cached state after successful Library deletion.

Keep Comics language, parody and character filters in memory per Library for the process lifetime. Keep keywords in LibraryQueryIntent. Prefer library root series and Default library display target remain application-wide shell preferences.

## Consequences

A Library property in SQLite would couple UI state to database migrations and the Rust bridge. Profile-local preferences avoid that dependency and stay on this installation. The trade-off is explicit cleanup on deletion and a migration across multiple preference writes. Each catalog records the original IDs until migration completes. Retrying a partial copy preserves fields already present and skips new or deleted Libraries, including after a restart. Failed migration is logged and retried on refresh without blocking the Library list. Database deletion and preference cleanup cannot be one atomic transaction.
