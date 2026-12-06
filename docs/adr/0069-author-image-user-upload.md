# ADR-0069: Author image is user-uploaded, not platform-fetched

## Status

Accepted; supersedes ADR-0025. Partially supersedes ADR-0024 image-resolution, Author alias, and `platform_display_name` clauses.

## Context

ADR-0025 made Author image depend on Creative platform HTTP adapters, `author_image_cache`, and Comic cover fallback, with Author alias derived from scraped `platform_display_name`. That stack is brittle, surprising for a local library, and conflicts with the product choice that identity images should be owned by the user.

## Decision

- **Author image** is user-selected per slot (avatar / background). The app generates and persists a thumbnail (SQLite BLOB keyed by Author id + slot) and stores detail HD bytes under ImageCache (`author_image/{author_id}/{slot}`); slots are independent and clearable.
- Unset slots show an empty placeholder with an upload affordance. Do **not** fetch platform profile images and do **not** use a Comic cover as Author image.
- Remove platform image adapters, refresh scheduling, `author_image_cache`, and the `platform_image` cache partition. Drop `author_links.platform_display_name` and retire **Author alias** as a domain concept.
- **Creative platform** and **Verified author** remain link-based completeness signals only; they no longer participate in image resolution.
- Author display name and Author links are edited in one adaptive form dialog. Link acceptance: absolute http(s) with a host; known Creative hosts must match a profile URL shape (pure validation, no network); Other hosts remain navigational. Metadata backup keeps Author links without display names and does **not** include Author image bytes.

## Consequences

### Positive

- Author image ownership is local, testable, and independent of third-party HTML.
- Verified author stays meaningful without implying official platform verification or scraped avatars.

### Negative

- Existing platform-cached images are discarded on migration; users must re-upload.
- FANBOX (and any brand missing from the icon pack) needs a small first-party glyph beside `simple_icons`.

### Migration / cache wipe

- SeaORM migration drops `author_image_cache` / platform columns. Legacy on-disk files under `image_cache/platform_image/` are removed by ImageCache **startup maintenance** (`wipe_legacy_platform_images`), not by the migrator touching the filesystem.

## References

- ADR-0024 — Author stable identity and Creative platform links (identity / verification retained)
- ADR-0025 — Superseded platform image sources
- ADR-0002 — Rust core owns file/DB I/O
- `GLOSSARY.md` — Author image / Author link / Creative platform / Verified author
