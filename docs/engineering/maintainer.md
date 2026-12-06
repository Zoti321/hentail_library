# Maintenance operations

## GitHub issues

Use `gh` inside the clone so the repository is inferred from its remote. The canonical tracker workflow is [issue-tracker.md](../agents/issue-tracker.md); state/category rules live in [triage-labels.md](../agents/triage-labels.md). Keep task history and individual verification results in issues/PRs rather than engineering guides.

## macOS PDF runtime

Runner's embed phase invokes `app/rust_builder/macos/embed_pdfium.sh` after Flutter
framework embedding. It combines the requested `ARCHS` from the pinned macOS
vendor slices into `Contents/Frameworks/libpdfium.dylib` and signs the embedded
library before Runner signing. Packaged macOS apps load that bundle path; native
Rust test executables retain the build-time vendor path. Keep App Sandbox enabled.
The Watch PDF smoke test exercises the sandboxed application path.

## Diagnostics and support

Follow ADR-0004 and ADR-0010 for diagnostics and data-profile isolation.

1. Ask the reporter to enable verbose diagnostics in Settings, reproduce, then export logs (a redacted ZIP by default).
2. Inspect `app_log.txt`, `rust_log.txt`, `diagnostics.json` and rotated `.bak` files.
3. For UI jank, disable verbose diagnostics and use `flutter run --profile` with DevTools Performance.
4. For Rust development logging, use `RUST_LOG=hentai_core::sync=debug flutter run` from `app/` in a shell supporting environment prefixes.

Redaction shortens paths and hashes Comic IDs. Request full logs only when the path is necessary and the reporter chooses that export mode with the privacy confirmation.

## SQLite contention evidence gate (browse vs sync)

Baseline (do not redesign without evidence):

- Connection pool: `max_connections(5)`, `min_connections(1)` in `core/crates/core/src/db.rs` (`open_connection`).
- Journal mode: default SQLite (not WAL). No `busy_timeout` policy change in this package.
- ADR-0026 fail-fast library write lock and ADR-0068 same-transaction search-doc maintenance stay in force unless a superseding ADR lands after evidence.

Repro checklist (gather logs; do not commit absolute DB paths):

1. Large library: start a long sync / Metadata refresh write window.
2. During the write window, submit a nonsense keyword on Library browse (zero-hit path).
3. Optionally leave a thumbnail BLOB backlog (post-sync cover workers).
4. Export diagnostics; search `rust_log.txt` for `sqlite_contention=locked_or_busy` or messages containing `database is locked` / `SQLITE_BUSY`.

Evidence gate: **no** WAL, read/write pool split, `busy_timeout` redesign, thumbnail-into-library-write-lock, or sync/FTS transaction surgery without captured busy/p95 evidence and a superseding ADR. Absence of locked/busy in logs means leave the pool alone.

## Tag dictionary import

ADR-0011 defines an idempotent import into the global Tag dictionary:

```json
{ "tags": ["tag-a", "tag-b"] }
```

A top-level string array is also accepted. Trim names, discard empty values, skip existing exact-name matches, and neither change/delete existing Tags nor attach them to Comics.

The metadata page's additional-actions menu accepts a local JSON file. Rust exposes `import_tag_dictionary`; Flutter's controller accepts bytes and also retains a network import capability. Use **Tag dictionary import** in issues/docs; EhTagTranslation is not a default data source.
