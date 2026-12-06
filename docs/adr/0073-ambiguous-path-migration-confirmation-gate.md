# ADR-0073: Ambiguous path migration confirmation gate

## Status

Accepted. Adds a human confirmation gate for duplicate content-digest migration candidates. Extends ADR-0055 (1:1 auto rekey); supersedes the “no confirmation UI” stance in ADR-0054 for ambiguous removed∩added groups.

## Context

ADR-0055 auto-rekeys only when exactly one removed and one added Comic share the same content digest. When multiple Comics on either side share a digest, sync silently skips rekey for that digest bucket. Operators cannot see or resolve those pairs before commit, and UI layers need a stable read model for adds, removes, eligible migrations, and unresolved ambiguity.

## Decision

Expose a **dry-run** comic library sync plan API that runs probe/scan, fingerprint preparation, and plan build **without** `apply_scan_replace_plan`. Persist ambiguous digest buckets as `path_migration_candidates` rows (`pending` | `confirmed` | `rejected`). Refresh pending rows on each dry-run and on sync commit planning; never auto-confirm.

Plan read model sections:

- adds / removes (comic id + path)
- eligible_migrations (1:1 digest auto pairs)
- ambiguous_migrations (cross product pairs with status)
- confirmed_migrations (confirmed rows still matching the current scan)

Commands:

- `confirm_path_migration` sets `confirmed`; the pair joins digest migration pairs on the next sync when digest evidence still matches.
- `reject_path_migration` sets `rejected`; sync treats the pair as ordinary orphan remove plus new import (no rekey).

Catalog mutation remains on library sync commit only. Candidate persistence is plan state, not catalog writes, and may run inside the sync transaction before apply.

Image set libraries stay out of scope; comic catalog sync only.

## Consequences

Duplicate-content moves require explicit confirmation before metadata continuity. Dry-run and preview may hold the library write lock when upserting candidates. Rejected pairs never auto-rekey even if the digest bucket later appears 1:1. Confirmed pairs that no longer match scan evidence are omitted from migrations until evidence aligns again.