# Offline publication-date OCR: production patterns

**Scope.** This note compares documented production patterns for offline OCR, date extraction, reviewable reports, evidence retention, guarded writes, and model delivery across Windows, Android, iOS, macOS and Linux. It informs ADR-0087; it does not amend that decision. Sources below are first-party project documentation or standards.

## Problem family and design shape

This is a **human-in-the-loop document extraction** problem with a durable review queue, plus an **optimistic-concurrency writeback** problem. The OCR result is a prediction, not catalog truth: Label Studio's documented workflow imports model predictions as read-only pre-annotations, then lets a human correct and submit an annotation separately. Its OCR example format supports text transcriptions and bounding boxes. [Label Studio: predictions](https://labelstud.io/guide/predictions.html)

The useful architectural split is: (1) collect immutable OCR observations; (2) derive date candidates and a report; (3) store explicit review decisions; and (4) apply an approved proposal through the existing Comic write owner. Keeping prediction, human decision and catalog value distinct is the key pattern. The report is the durable artifact; rerunning OCR creates a new run/revision rather than silently mutating what a person already reviewed.

## OCR observations and evidence

OCR engines can provide enough structure to make a result inspectable. Apple Vision returns text observations with top candidates, confidence and normalized bounding boxes; its documented use is on-device, including offline scenarios. [Apple Vision: recognize text](https://developer.apple.com/documentation/vision/recognizing-text-in-images) Tesseract can emit TSV/hOCR instead of plain text, including geometry and confidence fields, and its documentation recommends testing preprocessing and page-segmentation choices because skew, scale and layout can materially affect recognition. [Tesseract output formats](https://tesseract-ocr.github.io/tessdoc/FAQ.html), [Tesseract quality guidance](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)

**Recommended evidence record:** preserve, per OCR observation, the Comic and Page identity, Page ordinal, source fingerprint/revision captured before decoding, original OCR text, confidence if exposed, and text-region coordinates in a documented coordinate system. A date candidate should link to one or more observations and retain its raw matched text, normalized value, precision (year/month/day), candidate status and extraction-rule version. Persist engine/backend, engine version, model identifier/version and model checksum, plus any preprocessing/crop transform needed to map the reported box back to the original Page. If a backend has no confidence or token-level boxes, represent those fields as unavailable; do not synthesize them.

The user-facing report should show the source Page and crop beside the raw text and proposed date, then make evidence, conflicting candidates, existing catalog date/lock state and review outcome visible. Confidence is a sorting/review aid, not a calibrated probability or proof that the date is the work's first publication. Engine confidence semantics differ, and OCR can misread clean-looking numeric strings. Retain unresolved, incomplete and conflicting cases instead of filling missing calendar components.

## Durable review and idempotency

Persist a run with explicit lifecycle and per-Comic outcomes (for example queued, processing, review-needed, accepted, rejected, unresolved, failed, cancelled). Store evidence and decision separately, including reviewer action/time and the candidate/revision decided on. Use stable uniqueness keys for run creation and per-Comic/Page/backend work; repeating a start or apply command should return the existing run/decision or report a conflict, rather than produce duplicate work or duplicate writes. These are application-level recommendations; Label Studio's prediction-versus-annotation separation is a useful reference, not a database schema mandate. [Label Studio: predictions](https://labelstud.io/guide/predictions.html)

Cancellation/restart behavior should be explicit: preserve completed evidence and decisions, mark unfinished work resumable or retry-required according to the product decision, and never infer that a partially completed batch was applied. A user must be able to reopen a report after restart and distinguish not-yet-reviewed items from completed work. For a new OCR rerun, preserve old report history or explicitly version it so the earlier review remains explainable.

## Conditional commit and repository fit

Keep Page decoding and OCR outside database transactions. At acceptance time, read the latest Comic and source state, then revalidate the expected Resource identity and relevant metadata/lock values inside the short write boundary. A conditional SQL update can encode the preconditions: SQLite documents that an `UPDATE ... WHERE` affects zero rows when its predicate is false, which gives a direct stale/conflict signal; use affected-row counts rather than treating a no-op as success. [SQLite UPDATE](https://www.sqlite.org/lang_update.html) SQLite transactions provide atomic all-or-nothing changes, while only one write transaction can be active at a time; in WAL mode readers can retain an old snapshot, so the writer must still revalidate against current state. [SQLite transactions](https://www.sqlite.org/lang_transaction.html), [SQLite isolation](https://www.sqlite.org/isolation.html)

For an accepted date, apply the same Comic metadata validation, published-date lock behavior and notifications as an ordinary user edit. Commit the Comic value, lock transition, report decision/applied status and an audit/result record atomically. If the conditional guard fails, leave catalog data untouched, record a stale/conflict outcome, and show the new current value for review. Retrying the same approved command must be idempotent; a different user edit must not be overwritten. Do not keep a transaction open while reading or preprocessing image bytes.

This aligns with current repository ownership: Rust owns the Comic aggregate write set and transactions; caller paths parse resources before entering a transaction and merge against current state within it. Existing Reader and Metadata refresh guidance also calls out source validation, latest locks, skip/failure outcomes, and that filesystem validation and database commit cannot be one atomic operation. [Rust write semantics](../engineering/rust-write-semantics.md) ADR-0087 already specifies persisted reports, revalidation of current metadata/locks/Resource evidence, a library write seam for cross-Comic writes, no OCR within a database transaction, and preservation of completed work on cancellation. [ADR-0087](../adr/0087-publication-date-recognition-reports.md)

Therefore, use the existing Library write coordinator for any multi-Comic apply operation, but keep OCR outside its lock. Apply accepted records with short per-Comic/short-batch transactions as supported by the existing owner API; do not invent a parallel Dart metadata writer or feed recognition into sync/refresh merge. The existing Rust public workflow boundary should own deterministic report and stale-write semantics; real-engine acceptance should separately measure actual sample-page performance and output.

## Engine and distribution options

| Route | Evidence from official sources | Fit and caveats |
| --- | --- | --- |
| Android ML Kit | Text Recognition v2 supports bundled models or a Google Play services model download; a request before the unbundled model is ready returns no result. Bundling trades larger app size for immediate availability. [Android setup](https://developers.google.com/ml-kit/vision/text-recognition/v2/android), [model installation paths](https://developers.google.com/ml-kit/tips/installation-paths) | A straightforward Android adapter; use bundled mode when first-run offline readiness is required. Downloaded mode needs an explicit installed/ready state and must not report a false empty OCR result. |
| iOS ML Kit / Apple Vision | ML Kit iOS statically links selected script SDK assets (its page estimates about 38 MB per script); Vision provides on-device OCR and candidate/confidence/bounds output. [ML Kit iOS](https://developers.google.com/ml-kit/vision/text-recognition/v2/ios), [Apple Vision](https://developer.apple.com/documentation/vision/recognizing-text-in-images) | Native Apple adapters avoid bundling a shared large model, but Vision is Apple-only and OS/API revisions affect available language behavior. ML Kit's per-script size can be costly. |
| Tesseract | Official docs describe source/build and trained-data distribution on Windows, macOS and Linux; its separate `tessdata_fast`/`tessdata_best` models document speed/accuracy tradeoffs and its TSV/hOCR outputs support provenance display. [Installation](https://github.com/tesseract-ocr/tessdoc/blob/main/Installation.md), [models](https://github.com/tesseract-ocr/tessdoc/blob/main/Data-Files.md), [TSV/hOCR](https://tesseract-ocr.github.io/tessdoc/FAQ.html) | Proven desktop choice with mature outputs; package native binaries and language/model files deliberately. Official docs do not establish one turnkey Flutter integration for all five target platforms; mobile packaging remains a separate engineering task. |
| PaddleOCR + ONNX Runtime | PaddleOCR has official Android SDK/AAR and iOS demo guidance using ONNX models; ONNX Runtime documents Android/iOS mobile packages and C/C++ packages for Windows, Linux and Mac. [Android demo](https://github.com/PaddlePaddle/PaddleOCR/blob/main/docs/version3.x/inference_deployment/cross_platform/android_deployment.md), [iOS demo](https://github.com/PaddlePaddle/PaddleOCR/blob/main/docs/version3.x/inference_deployment/cross_platform/ios_deployment.en.md), [ORT mobile](https://onnxruntime.ai/docs/tutorials/mobile/), [ORT C++](https://onnxruntime.ai/docs/get-started/with-cpp.html) | The strongest candidate for a shared model family across all five platforms if one wants similar OCR behavior, but each OS still needs its native runtime/binding, packaging, ABI, performance and licensing validation. The official mobile examples are not a drop-in Flutter/Rust integration. |

No cited source establishes a single OCR API that is turnkey, offline, equally packaged and equally accurate across all five targets. Normalize each backend behind a small OCR adapter contract (observations, bounds, confidence optional, backend/model provenance, availability/error status) and keep date parsing/ranking in shared deterministic code. Treat platform OCR engines as replaceable implementations, consistent with ADR-0087.

For bundled model files, Flutter documents explicit asset declarations and runtime asset-bundle access. [Flutter assets](https://docs.flutter.dev/ui/assets/assets-and-images) For user-downloaded models, retain a manifest with engine/model version, supported scripts, expected size and checksum; download to staging, verify, then publish atomically to an app-managed model directory. Expose model status (not installed/downloading/ready/failed) and require a completed-ready state before a run begins. Those integrity and state-machine details are recommendations to make offline behavior and reproducibility testable.

## Repo-specific recommendation

1. Preserve ADR-0087's bounded trailing-page scope and offline/local-only boundary; create a durable report/run before applying metadata.
2. Keep OCR output as immutable evidence and date candidates; make human review the normal path and make any skip-confirmation path a separately gated, narrow policy.
3. Use a platform adapter with explicit capability/model readiness. First benchmark realistic Japanese/Chinese/Latin publication-page samples on all five target families. A reasonable comparison set is Apple Vision for Apple clients, ML Kit for mobile, Tesseract for desktop, and PaddleOCR/ONNX when one model family across platforms is more valuable than native integration simplicity.
4. Store candidate precision rather than fabricating dates, and render evidence regions over the original Page with a clear coordinate transform.
5. At apply, use existing Rust Comic write semantics and the Library write seam. Recheck Resource evidence, current date and lock, conditionally commit, and persist conflicts as report outcomes. Never treat parser output as Metadata Provider input or a sync/refresh scan value.
6. Validate separately: deterministic mocked-adapter workflow tests for run persistence, cancellation, restart, duplicate requests, review decisions, stale-resource conflicts and idempotent apply; a curated real-image benchmark for OCR quality, language/script coverage, latency, model size and offline readiness. Windows-only host tests are not device/host validation for Android, iOS, macOS and Linux, as current repository guidance already notes. [Metadata writeback verification](../engineering/metadata-writeback.md)

## Primary references

- [Label Studio: importing pre-annotations/predictions for review](https://labelstud.io/guide/predictions.html)
- [Apple Vision: recognizing text in images](https://developer.apple.com/documentation/vision/recognizing-text-in-images)
- [Google ML Kit: Android Text Recognition v2](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
- [Google ML Kit: iOS Text Recognition v2](https://developers.google.com/ml-kit/vision/text-recognition/v2/ios)
- [Google ML Kit: model installation paths](https://developers.google.com/ml-kit/tips/installation-paths)
- [Tesseract: output formats and FAQ](https://tesseract-ocr.github.io/tessdoc/FAQ.html)
- [Tesseract: improving output quality](https://tesseract-ocr.github.io/tessdoc/ImproveQuality.html)
- [Tesseract: model data files](https://github.com/tesseract-ocr/tessdoc/blob/main/Data-Files.md)
- [PaddleOCR: Android deployment](https://github.com/PaddlePaddle/PaddleOCR/blob/main/docs/version3.x/inference_deployment/cross_platform/android_deployment.md)
- [PaddleOCR: iOS deployment](https://github.com/PaddlePaddle/PaddleOCR/blob/main/docs/version3.x/inference_deployment/cross_platform/ios_deployment.en.md)
- [ONNX Runtime: mobile deployment](https://onnxruntime.ai/docs/tutorials/mobile/)
- [ONNX Runtime: C++ packages](https://onnxruntime.ai/docs/get-started/with-cpp.html)
- [Flutter: assets and images](https://docs.flutter.dev/ui/assets/assets-and-images)
- [SQLite: UPDATE](https://www.sqlite.org/lang_update.html)
- [SQLite: transaction control](https://www.sqlite.org/lang_transaction.html)
- [SQLite: isolation](https://www.sqlite.org/isolation.html)
