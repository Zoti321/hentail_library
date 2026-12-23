# ADR-0091: Shared offline publication OCR runtime

## Status

Accepted, 2026-12-15. Extends ADR-0087 and supersedes its requirement to finish a five-platform engine comparison before adapter implementation. The maintainer explicitly authorized proceeding with an available Android emulator and deferring Apple runtime validation to later feedback. This does not establish five-platform acceptance or equivalent recognition quality.

## Decision

Use the community PaddleOCR PP-OCRv5 mobile detector and multilingual recognizer through ONNX Runtime, behind the replaceable offline OCR contract. The Flutter `onnxruntime` FFI package supplies the bindings. Runtime and model identities remain separate: observations record the actual runtime version, and downloaded models are pinned by source revision, byte count and SHA-256. Model preparation, preprocessing, geometry mapping and date rules are application integration code; the neural recognition models and inference runtime are reused community implementations.

Keep model downloads explicit, versioned and verified before publishing a ready bundle. Page images never enter the downloader or a network inference API. Each new task requires confirmation by default. The Rust report, review and conditional metadata commit rules in ADR-0087 continue to apply.

Preserve the current application OS deployment targets. Native runtime packaging may differ by platform while retaining the same model and observation contract. A successful host test is evidence for that host only. Android emulator execution and Apple device execution must be recorded separately; absent results remain unverified and must not be presented as passing acceptance.

## Consequences

A shared model route reduces semantic differences between adapters and avoids maintaining several OCR implementations. It adds model assets, native inference dependencies and application-owned image preprocessing. Vertical, rotated and degraded copyright pages still require empirical evaluation; conservative unresolved outcomes are preferable to incorrect automatic dates.

The synthetic corpus and scoring procedure remain available under `scripts/ocr_benchmark/` for continued native-route comparison and platform acceptance. They do not manufacture measurements or satisfy missing device evidence. Current model setup, licensing and operational details belong in the engineering guide; task measurements belong in the implementation issues.
