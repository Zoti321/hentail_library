# ADR-0074: Image set content-verified Path migration

## Status

Accepted. Extends ADR-0055 to Image set libraries (directory sets only). Root-archive Image sets remain out of scope (ADR-0071).

## Context

Image set catalog identity is path-derived (`image_set_id` from library id and first-level folder `relative_path`). A folder rename therefore appears as delete plus insert, which drops workspace order, exclude flags, submissions, facet bindings, name locks, thumbnails, trash state, and Unclassified parent links. Comic libraries already persist content fingerprints and rekey on unique digest matches (ADR-0055). Image set libraries need the same continuity for directory sets without ADR-0073 confirmation UI (ambiguous digest groups stay ordinary delete plus insert).

## Decision

Persist **`image_set_content_fingerprints`** keyed by `image_set_id` with a versioned SHA-256 digest of **catalogued root-loose images only** under the set (ADR-0071). Order loose paths by natural filename sort; apply the ADR-0055 rule that naturally equivalent filenames yield **no digest**. Use the same `sha256-pages-v1:` bucket style as comic image directories.

Prepare digests **outside** the Image set sync write transaction via `ResourceAccess`, with cancellation checks between files, cache reuse when loose count, total size and max modified ms match the saved observation, and commit fingerprints only after a successful sync (including rekeys).

During plan build, pair removed and added set ids when exactly one removed and one added set share the same digest **and** the removed row has a stored fingerprint. Ambiguous buckets and missing digests perform ordinary delete plus insert. Incomplete set observations keep existing conservative retention rules.

Apply Path migration in the sync transaction: rekey `image_sets` and child tables listed in **`IMAGE_SET_CHILD_TABLES`** in `path_migration/persist.rs`, rewrite `image_set_images` ids and `carrier_relative_path` prefixes, remap submission member and thumbnail image ids, and update optional `unclassified_resources.image_set_id`. Preserve metadata locks, facets, workspace state, submissions, thumbnails, and `deleted_at`.

Fingerprints are continuity evidence, never Image set identity. Explicit Local library root changes already retain relative-path ids and do not use this path.

Image set ambiguous digest migration has **no** ADR-0073 candidate gate and **no** confirm UI in this decision.

## Consequences

In-library folder renames with unchanged root-loose content regain automatic metadata and workspace continuity after at least one prior sync stored a fingerprint. Duplicate identical sets on disk remain ambiguous. Operators who delete fingerprints before a rename lose automatic continuity. Full loose-file hashing adds sync I/O proportional to set root images.