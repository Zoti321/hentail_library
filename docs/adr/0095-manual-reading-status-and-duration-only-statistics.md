# ADR-0095: Manual Comic reading status and duration-only reading statistics

## Status

Accepted

## Context

Reaching the last page cannot distinguish reading, previewing and rereading. A sticky automatic completion count therefore cannot represent the reader's intent. Users also need an offline reading list independent of external metadata bindings.

## Decision

Store one optional manual reading status per Comic: want to read, reading, read, on hold or dropped. Only an explicit user command sets or clears it. Unset is absence, not a sixth status. The local reading domain owns this state in a separate attachment table; catalog scans, metadata refresh, source bindings, Series operations, progress and statistics do not write it. Comic identity migration retains it, trash/restore preserves it, and permanent Comic removal removes only its own attachment. Comic detail edits it and Comic browse filters by it.

Replace the automatic Finished comic statistic introduced by #479 with duration-only statistics. Preserve published migrations and lifetime milliseconds. A forward migration permanently discards automatic completion marks without converting them to manual status or estimating reading time. Remove runtime mark creation, history backfill, catalog-visibility counting and mark rekey/cleanup dependencies.

Reader owns session qualification and foreground timing. Use a monotonic clock; pause in the background and resume the same open without resetting its ten-second qualification threshold. Once an open accumulates ten foreground seconds, include all earlier foreground fragments and every later positive increment. Closing or switching Comic ends qualification; separate short opens do not combine. Only ordinary non-incognito Comic sessions contribute. Progress/history remains an independent write.

Attribute measured foreground fragments to device-local calendar dates, splitting at local midnight without adding elapsed time from wall-clock changes. Statistics receives only dated durations and the current local date, never Comic identity, pages or a completion flag. Core atomically adds positive increments to lifetime and the current-date subtotal and notifies only after commit. Persist no daily history or per-Comic ledger. Refresh the current date without a new session at subscription, midnight and foreground restoration. An actual old-database upgrade shows the partial-first-day notice only on its upgrade date; a fresh database does not.

Home presents today's duration first and lifetime duration second in one section. Zero, less than one minute, loading and failure remain distinguishable, including localized and accessible labels. No finished count, reading intention inference, streaks or attention estimation is added.

## Consequences

Automatic completion marks cannot be recovered by rolling back this migration. Manual status, history, progress and lifetime duration survive the upgrade. Current-day totals cannot be reconstructed for a previously discarded date, by design. This supersedes the automatic Finished comic contract in #479 and the earlier no-daily-subtotal restriction while retaining the Reader/history ownership decisions in ADR-0005 and ADR-0038.

Specifications: [#741](https://github.com/Zoti321/Eromi/issues/741), [#753](https://github.com/Zoti321/Eromi/issues/753).
