# ADR-0087: Publication date recognition produces a reviewable report

## Status

Accepted, 2026-12-12. Product and architecture decision; implementation is pending [specification #705](https://github.com/Zoti321/hentail_library/issues/705) and its child issues #706–#712. The production-pattern research note is [offline-publication-date-ocr-design.md](../research/2026-12-12-offline-publication-date-ocr-design.md).

## Decision

Publication date recognition is a user-initiated, offline supporting capability for Comics in Local libraries on Windows, Android, iOS, macOS and Linux. It reads only a bounded trailing Page range and produces a persistent Publication date recognition report before metadata changes. Model observations, extracted candidates, human review decisions and Comic metadata are separate facts: recognition is evidence collection, not authority to replace catalog values. This follows the established human-in-the-loop document-extraction pattern and is distinct from Library sync, Metadata refresh and the Metadata Provider scan-merge path (ADR-0007/0075).

Confirmation is required by default. Users may skip confirmation for one task, allowing only unambiguous complete dates to fill currently empty, unlocked fields. Engine confidence is optional and is never a calibrated probability or sufficient auto-apply condition by itself. Existing dates and locked fields still participate in reporting and require explicit per-item override. Accepted dates use the Comic user-metadata write semantics, including date auto-lock and the existing opt-in Resource metadata embedding lifecycle (ADR-0057). Short conditional commits recheck current metadata, locks and Resource evidence and record the report outcome atomically, preserving concurrent user edits and idempotent retry. Cross-Comic writes retain ADR-0026's Library write seam; image reading and OCR never span a database write transaction.

The date sought is the work's first-publication date, not a printing, reprint, translation or scan date. Incomplete or ambiguous evidence remains unresolved; missing calendar components are never invented. OCR operates through replaceable platform adapters, with deterministic workflow acceptance at the Rust public workflow boundary (ADR-0018) and separate real-engine sample validation. Models may be downloaded before use; Page images are never sent to a recognition service.

## Consequences

Reports make potentially incorrect recognition visible and permit delayed review after restart. Immutable OCR evidence records retain Page identity, source revision, raw text and available text-region geometry; candidates and human decisions refer back to that evidence, while OCR reruns create a new attempt. Cancellation preserves completed entries and committed changes; interrupted work is retried explicitly rather than resumed automatically. This costs persistent task/report state and conditional writes, but avoids silently treating OCR as trusted scan metadata. Reader-neutral Page access must preserve active Read sessions, history and progress and must not trigger Reader-open writeback. Engine selection follows a benchmarked comparison of native platform backends and a shared ONNX model/runtime, rather than assuming either is turnkey across five targets. Remote libraries and automatic sync-triggered recognition remain out of scope.
