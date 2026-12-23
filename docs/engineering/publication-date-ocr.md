# Publication date OCR operations

## Runtime and scope

ADR-0087 and ADR-0091 define report/review/write behavior and the shared-model decision. `OfflineOcrEngine` is the platform adapter; Rust owns task state, immutable evidence, candidate rules and conditional metadata commits. No recognition runs automatically on import, sync, startup or report reopen.

The adapter uses `onnxruntime` 1.4.1's versioned C API with CPU execution and two intra-op threads. Windows/Linux/macOS native binaries are supplied by that package; iOS uses its CocoaPods dependency. Android suppresses the package's older ARM-only JNI copies and uses a single Maven `onnxruntime-android:1.22.0` dependency for all ABIs, including x86_64. Do not restore `pickFirst` for different runtime versions. Check the actual packaged ELF `LOAD` alignment and ABI set during Android release acceptance. Observations record `OrtEnv.version`, because a Dart package version is not proof of its bundled native version.

The package declares iOS 11 and macOS 10.14 minimums; application deployment targets remain authoritative. Initialization is checked before task start. Missing native libraries or an unsupported device yield an explicit failure, never an empty OCR result. Linux runtime availability and Apple runtime execution require platform verification; a Windows test does not establish their acceptance.

Current build declarations are distinct from executed-device evidence:

| Platform | Application/runtime declaration |
| --- | --- |
| Android | Pinned Flutter 3.47.8 defaults: minimum API 24, compile/target API 36, NDK 28.2.13676358. The resolved ONNX 1.22.0 AAR also requires API 24; the older Dart plugin's API 21 declaration is not the final application floor. |
| iOS | Application deployment target 13.0; the ONNX pod's 11.0 declaration does not lower it. Runtime execution is explicitly deferred. |
| macOS | Application deployment target 10.15; the ONNX package's 10.14 declaration does not lower it. Runtime execution is explicitly deferred. |
| Windows | x64 native runner and packaged ONNX DLL; this integration declares no additional numeric Windows version floor. |
| Linux | GTK 3 native runner and packaged ONNX shared library; no universal distribution/glibc minimum is declared. |

Recheck resolved manifests when updating Flutter, the runtime or plugins. Named
device results do not prove every OS version or ABI permitted by declarations.

Desktop PDF access must remain relocatable alongside OCR's other Local formats.
Linux bundles the matching vendored `libpdfium.so` under the executable's `lib/`
directory; Windows loads its packaged adjacent `pdfium.dll`. A present but
unloadable packaged library fails explicitly, including broken links or path
access errors. Cargo/development executables without a packaged library retain
the compile-time vendor fallback. Validate actual copied bundles with that vendor
library unavailable, and verify that a corrupt packaged copy fails even when the
development vendor library is available. Ordinary PNG OCR smoke alone does not
exercise this dependency or prove portable PDF support.

The FRB cdylib build script explicitly requests 16 KiB maximum/common ELF page
alignment on Android for all profiles. Cargokit invokes NDK clang directly, so
CMake flexible-page options alone do not configure this Rust library. Inspect
every packaged 64-bit native library and the ZIP payload offsets independently;
linker settings are not evidence of device execution or whole-APK compatibility.

For unsplit APKs, dependency JNI filters follow the Flutter SDK's selected
`target-platform` mapping. A single-architecture build must not retain runtime
libraries for another ABI without that ABI's Flutter and FRB application.
Default universal builds use the SDK's default ABI set; per-ABI splits retain
Flutter's split configuration. The pinned SDK supports `android-arm`,
`android-arm64` and `android-x64`, not `android-x86`. Check actual package entries
after building; ABI configuration alone is not distribution acceptance.

## Report assessment and review

### Single-Comic metadata editing

Use one recognition action beside the publication-date field. A click performs
readiness checking, downloads/verifies missing models if necessary, and starts
recognition of ten trailing Pages. Show one in-button progress indicator throughout;
users do not manage model setup, scan options, raw OCR or per-token warnings here.
First use still requires network access for model delivery; Page images remain local.

Show only distinct, complete, non-excluded date choices, or a concise localized
empty/failure/unsupported message. Never choose arbitrarily between dates. A date
choice changes only the current draft; ordinary Save commits and Cancel discards it.
Batch reports retain detailed evidence and strict automatic-write protections.

The profile-scoped per-Comic session survives editor dismissal and tab navigation.
In-flight work continues, with no implicit metadata save. Reopening restores its
loading/result state without starting again. Completed results expire after 30
minutes; users can explicitly recognize again before then. This is an in-memory
session cache, not process-death continuation or a claim that a changed Resource
was rescanned. Profiles dispose sessions and cancel outstanding work. Cache expiry
never starts work or changes a draft. Selecting cached results still requires an
explicit user action and ordinary Save.

Use M3E buttons, theme spacing, an emphasized size transition, and bypass size
animation under reduced motion. Keep the progress indicator associated with its
action and give it a localized semantic label. Do not present implementation
exceptions. Follow [Material progress guidance](https://material-web.dev/components/progress/)
and [progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/):
this contextual assistant serves date entry, while batch reports own detailed review.

The public report includes an assessment version alongside each immutable attempt. Execution (`Pending`, `Complete`, `Partial`, `Failed`), extraction (`CandidatesFound`, `Unresolved`, `NotFound`), Page-associated quality warnings, hard execution errors and automatic-apply blockers are separate facts. A complete calendar candidate remains reviewable when unrelated text has quality warnings; this is successful candidate extraction, not a failed OCR task. Quality warnings, incomplete or failed reads and uncertain first-publication context still block automatic application.

Historical attempts remain unchanged. The versioned read projection recognizes legacy writers that copied quality warnings into their error lists, removing only corresponding exact occurrences from the projected hard-error list. Other errors remain hard errors. Recorded review/apply receipts retain their own outcome and never become a new metadata write merely because the report is opened. Retry is for unfinished, failed, partial or stale work; completed warning-only evidence can be reviewed without repeating OCR.

The eligibility shown in a report describes its scanned snapshot. Every actual commit still rechecks source evidence, current Comic identity, date, field lock and cancellation. Existing or locked values need explicit per-entry permission. Contact identifiers and URLs are excluded from date candidates; independent partial dates and conflicting calendar evidence remain available for review.

Task capture and conditional review reserve SQLite's writer before reading their
transaction snapshots. This prevents a deferred read-to-write upgrade from
failing against ordinary sync/thumbnail writers. The first statement changes no
rows; the reservation covers only the short capture or commit transaction.
Source verification and OCR remain outside it. Existing receipts are rechecked
inside the transaction, and metadata plus the applied receipt still commit
atomically.

Each engine retains one dedicated isolate and its detector/recognizer sessions after readiness. Pages run serially through that worker; a changed verified bundle replaces the worker. Cancellation messages carry the request identity so an earlier cancellation cannot affect the next Page. Disposal cancels active work, awaits the native call's cooperative completion, and releases both sessions and the runtime. A failed worker is discarded before retry. Composition must dispose the concrete gateway with its provider container.

The concrete gateway owns at most one active report run. Cancellation marks that run before cancelling the native waiter; queued requests from that run cannot restart inference. Gateway disposal cancels the native task before releasing the engine and suppresses late application notifications. Model preparation has a separate optional cancellation capability exposed by the preparation UI, including route disposal. Cancellation closes the active download client to interrupt pending response headers and stalled response bodies; image processing and native inference stop cooperatively at their cancellation checkpoints. Backgrounding alone does not silently change a task's policy.

`OfflineOcrEngine.lastTimings` records the last request's image hash, model integrity, native raster preparation, worker readiness, decode, detection, recognition and total inference time in microseconds. These diagnostics do not affect date eligibility. Model hashes are still verified on each request; session reuse does not replace integrity checks. The opt-in native test records initial readiness and subsequent Page metrics, verifies cancellation followed by a new request, and keeps the same synthetic inputs for comparison. Compare runs on the same host under the same load; warm worker readiness alone does not establish an end-to-end speedup. Crop orientation attempts remain unchanged until a separate measured quality/performance comparison justifies altering them.

Native Float32 outputs are read through synchronous borrowed views of the ONNX CPU tensor. DB and CTC consume those views before the owning `OrtValue` is released; only detached boxes, text and scores leave the callback. Type, rank, dimensions and output element budgets are checked before exposing the view. Do not retain a view or make its callback asynchronous. The detection and recognition stage timers include their respective postprocessing; compare end-to-end Page timings when evaluating older implementations that timed only inference and tensor conversion.

## Models and verified setup

The fixed upstream source is [nakamura196/ppocrv5-mobile-web-onnx](https://huggingface.co/nakamura196/ppocrv5-mobile-web-onnx/tree/dc7e2271c00d961a4c0a38dcebe23beb735ba33e), commit `dc7e2271c00d961a4c0a38dcebe23beb735ba33e`. It converts [PaddleOCR PP-OCRv5](https://www.paddleocr.ai/main/en/version3.x/pipeline_usage/OCR.html) mobile weights to ONNX, retaining the multilingual Chinese (simplified/traditional), Japanese and English recognizer. The model card documents conversion with paddle2onnx 2.1.0, opset 14; the downloaded model headers declare IR 7. These are compatibility inputs, not a quality guarantee.

| Asset | Bytes | SHA-256 |
| --- | ---: | --- |
| `PP-OCRv5_mobile_det.onnx` | 4,766,440 | `6bdf743af375b13fbbeeb47a91a40063af5bfb7a7f197f6df8cb990dc827e5d6` |
| `PP-OCRv5_mobile_rec.onnx` | 16,537,064 | `1205c2e14cc3ecaf7a57fe14736521ded32489603c40d98e36fe4212a70d8be5` |
| `PP-OCRv5_mobile_rec.dict.json` | 110,781 | `02c0a0121c577dfa211f11de21084e3abd23478a77ea4fbdf71ee7a3e990a717` |

Total downloaded model data is 21,414,285 bytes, separate from installed native-runtime/app size. The bundle provenance checksum is SHA-256 of the three lowercase asset hashes above, joined with LF and no trailing LF: `d262a9e6415859d3d7be127ee75aa4b06dac39a90bbbaa52aa04eeb7f06046ea`.

Models are Apache-2.0, attributed to PaddlePaddle Authors; ONNX conversion is attributed to Satoru Nakamura. [ONNX Runtime](https://github.com/microsoft/onnxruntime/blob/main/LICENSE) and the [Dart FFI package](https://pub.dev/packages/onnxruntime/license) use MIT. Preserve notices and review licensing when replacing models/runtime; do not assume a new dictionary or conversion has the same redistribution terms.

Native runtime attribution is separate from the Dart wrapper's license.
`assets/licenses/` bundles the following unmodified upstream files; the existing
pubspec directory asset includes them in every platform bundle. `OfflineOcrEngine`
registers each native version's license and third-party notices with Flutter's
license registry beside the model notice. Both versions are included to keep the
attribution available before runtime initialization; listing a version does not
claim that every optional dependency in its upstream notices is enabled locally.

| Asset basename | Upstream source | SHA-256 |
| --- | --- | --- |
| `onnxruntime-1.15.1-LICENSE.txt` | [v1.15.1 LICENSE](https://raw.githubusercontent.com/microsoft/onnxruntime/v1.15.1/LICENSE) | `2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c` |
| `onnxruntime-1.15.1-ThirdPartyNotices.txt` | [v1.15.1 notices](https://raw.githubusercontent.com/microsoft/onnxruntime/v1.15.1/ThirdPartyNotices.txt) | `e2f0c1fa97141c2fb91484bb9016ed0a558534bab537c90ee12ce471412aa4d0` |
| `onnxruntime-1.22.0-LICENSE.txt` | [v1.22.0 LICENSE](https://raw.githubusercontent.com/microsoft/onnxruntime/v1.22.0/LICENSE) | `2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c` |
| `onnxruntime-1.22.0-ThirdPartyNotices.txt` | [v1.22.0 notices](https://raw.githubusercontent.com/microsoft/onnxruntime/v1.22.0/ThirdPartyNotices.txt) | `e9e90971a8e75a9a8ac0c6412e29c1202d079998389915aa485f46c816c3b4cc` |

The two MIT files are byte-identical; third-party notices differ and must remain
versioned. LF Git attributes preserve these exact upstream bytes on Windows.
When updating the bundled desktop/iOS or Android runtime, fetch its tagged
Microsoft license and complete notices verbatim, update these hashes and registry
labels, and verify both asset loading and license export. Retain the wrapper's
independent MIT attribution; it is not a substitute for native runtime notices.

Setup is initiated by the recognition action for single-Comic assistance, or explicitly in batch reports. Models live under application support, in `default/publication-ocr` for release and `dev/publication-ocr` for debug/profile. An injected model root is supported for tests. Downloads use a new unpublished staging generation, fixed HTTPS URLs, byte limits and SHA-256 checks. The generation is published only after all three assets verify; an atomic `current.json` pointer selects it. Readiness rechecks every selected file and initializes both native sessions. Interrupted downloads or corrupt files cannot become ready. Failed/interrupted generations remain available for manual cleanup; no recursive cleanup is performed.

Model setup requires Android's `INTERNET` permission in the main manifest and
the macOS sandbox `com.apple.security.network.client` entitlement in both release
and debug/profile. Debug tooling permissions alone do not authorize outbound
connections in a distributed app. These capabilities allow explicit model setup
and existing remote Library operations; recognition still has no page-upload or
network-inference path. Entitlement declarations are not Apple runtime evidence.

Recognition has no network path. Setup requires connectivity to Hugging Face and its download redirects, but no Page bytes or OCR text are uploaded. A ready bundle can be used offline. Model changes require a new manifest version, measured compatibility and corpus checks; do not overwrite the pinned hashes to bypass an integrity failure.

## Image processing and evidence

Page bytes are limited to 64 MiB and 100 million source pixels. Sources above 16 million pixels use Flutter's native decoder to create a recognition raster with a maximum edge of 3072 pixels before entering the inference isolate. Smaller sources retain their original bytes. The detector long edge is 1280 pixels, recognition input height 48/maximum width 1536, with at most 256 text regions. Requests beyond a bound fail explicitly. These are resource ceilings, not recognition speed or quality promises. Cancellation is cooperative between native inference calls and preserves Rust's completed report entries.

The adapter applies Paddle BGR normalization, DB probability-component extraction and boundary padding, then CTC greedy decoding with the pinned character dictionary. It detects at 0/90 degrees and evaluates crop orientations; upright vertical glyph columns also have an explicit horizontal reflow route. Low-confidence or blank detected text is retained with quality warnings. Those warnings block automatic application while complete calendar candidates remain reviewable; they are separate from hard execution errors. Exceeded processing budgets produce explicit failures instead of silently dropping evidence. Orientation confidence is internal to OCR and never authorizes metadata writes.

Crop orientations and vertical reflow images are materialized one at a time in the existing attempt order. Cancellation is checked after model verification and raster preparation before entering the next expensive stage. These changes do not replace model hashing or alter recognition thresholds, the trailing-page range or evidence retention. Measure their memory and timing effects before claiming a performance improvement.

Reported regions use recognition-raster pixels: top-left origin, x right, y down. Crop scaling and 90-degree rotation are mapped back to that raster before reporting; `input_to_page` records the horizontal/vertical scale to the original Page, or identity when no source reduction was needed. Its `raw_text` joins actual decoded text lines; blocks retain line text, boxes and the recognizer's backend-specific mean token score. The pipeline version in provenance identifies normalization, cropping, rotation, reflow and decoding rules. Candidate/date validation remains a separate Rust operation.

For real-model geometry acceptance, run the opt-in target
`integration_test/publication_ocr_geometry_test.dart` on a native Flutter device
with `OCR_GEOMETRY=true` and optionally `OCR_MODEL_ROOT` pointing to an existing
verified store. It checks off-center, 90-degree rotated and reduced large Pages
against synthetic ink bounds computed from the original pixels. Actual date text,
mapped coverage and region size must pass; a whole-Page box is insufficient.
This target verifies engine observation geometry, not the review viewer or Rust
candidate linkage. Keep actual execution logs separately from target existence.

Run `integration_test/publication_ocr_model_recovery_test.dart` with
`OCR_MODEL_RECOVERY=true` to exercise setup and integrity recovery using fresh
isolated storage and two actual downloads of the pinned bundle. The target
injects an HTTP-creation failure, retries preparation, corrupts one real model
byte without changing its size, requires readiness rejection, downloads a new
verified generation and recognizes a synthetic date after repair and reopening.
It retains old generations and rejects current-isolate HTTP creation on the last
recognition. This is not OS-wide network isolation; execution must be recorded
on each available platform separately.

## Reproducible acceptance

Use the [benchmark procedure](publication-date-ocr-benchmark.md) for fixed-corpus repeated measurements and native package inventories. Implementation changes and acceptance evidence are separate: record the source revision and leave newly changed paths unverified until their checks have actually run.

The deterministic workflow tests inject an engine and are separate from real-model acceptance. The real adapter test is `app/test/features/publication_date_recognition/offline_ocr_engine_test.dart`. Ordinary Flutter test runs check readiness/integrity/CTC behavior without downloading or loading native models. To enable real inference, set `OCR_MODEL_SOURCE` to a directory holding the three pinned assets. On Windows, put the package's `windows` native directory on the test process PATH, then run from `app/`:

```powershell
flutter test test/features/publication_date_recognition/offline_ocr_engine_test.dart --dart-define=OCR_MODEL_SOURCE=C:/path/to/models
```

The borrowed-tensor boundary has literal-value, dtype/rank rejection and callback-failure/reuse tests. Enable its native cases with `flutter test test/features/publication_date_recognition/ort_float_tensor_test.dart --dart-define=OCR_NATIVE_TENSOR_TEST=true`, using the same native library PATH. Its CTC and detector-bound tests also run without native libraries. For representation-only optimizations, compare the complete six-fixture observation payloads, including text, regions, scores, quality warnings and provenance; a matching date alone does not establish unchanged recognition.

The opt-in negative corpus exercises actual model observations through Rust extraction and automatic-apply policy. Run `offline_ocr_engine_test.dart` with `--plain-name "real offline negative corpus"`, `--dart-define=OCR_MODEL_SOURCE=<models>` and `--dart-define=OCR_NEGATIVE_CORPUS=true`. It generates no-date text, an email containing date-like digits and an incomplete year/month. It asserts meaningful OCR output, no complete candidate, no automatic date and unchanged empty/unlocked metadata even with confirmation disabled. These cases are targeted regressions, not a population accuracy estimate.

For user-authorized real-library validation, `real_library_acceptance_test.dart` accepts `OCR_LIBRARY_MANIFEST` and `OCR_MODEL_SOURCE`. Keep the manifest, source copies and resulting OCR reports outside Git. Each manifest sample supplies `sample_id`, `source_path`, `copied_path`, `resource_type`, `sha256`, `expected_published_at_ms` and `expected_date_utc`. The harness verifies that copies differ from source paths, creates a fresh database, and seeds confirmed dates only on the copies. It processes ten trailing pages through the real Flutter engine and Rust/FRB workflow, writes private measurements and asserts that report-only recognition preserves dates and locks. It reports matching candidates, mismatches and unresolved/failure outcomes without inventing a recall threshold. EPUB samples are excluded from this ground-truth comparison because website assembly timestamps are not necessarily first-publication dates; EPUB page access remains part of format support.

Add `--dart-define=OCR_LIBRARY_VERIFY_REVIEW=true` to exercise empty publication fields instead of seeded dates. This mode verifies that recognition leaves fields empty and unlocked, a manually accepted confirmed candidate saves and locks the expected date, and repeating the same decision returns the same receipt without another write.

Watch runs three separate integration targets on each supported platform: `pdf_reader_smoke_test.dart` checks the Reader, `publication_ocr_engine_test.dart` checks actual model setup/native inference, and `publication_date_workflow_smoke_test.dart` checks actual OCR, Rust report persistence, confirmation UI, saved date/lock and idempotent review receipts on isolated synthetic data. These smoke tests do not establish broad recognition accuracy or every platform lifecycle behavior. From `app/`, reproduce the Windows sequence with:

```powershell
foreach ($smokeTest in @('pdf_reader_smoke_test.dart', 'publication_ocr_engine_test.dart', 'publication_date_workflow_smoke_test.dart')) {
  flutter test "integration_test/$smokeTest" -d windows --timeout 10m
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
```

For Android, run each target with `flutter drive --driver=test_driver/integration_test.dart --target=integration_test/<target> -d <device-id> --timeout 600`. For iOS/macOS, use `flutter test integration_test/<target> -d <device-id> --timeout 10m`; Linux uses `xvfb-run -a flutter test integration_test/<target> -d linux --timeout 10m`. The native engine target performs explicit model setup, so its first run needs model-download connectivity. Follow `.github/workflows/watch.yml` for platform native dependencies and build prerequisites. CI wiring is executable coverage intent; only an actual platform run establishes its result.

For offline acceptance, confirm that the verified model generation survives in application support before disabling device networking. An uninstall/reinstall that clears application data also removes the models; a subsequent setup failure proves missing-model behavior, not failure of prepared offline recognition. Keep the installation and model data when testing offline restart.

The report workflow smoke prepares models explicitly, disposes the first engine, then constructs a new engine against persisted application support with HTTP client creation rejected. Recognition, review and persistence run under that restriction. This checks model reuse without retained native sessions; it does not simulate process death or disable every operating-system network interface.

The same smoke also reads a separate synthetic explicit first-publication Page:
confirmation leaves its date empty and unlocked; opting out for a new task fills
and locks the date. Reopening and rerunning the terminal report must preserve one
decision receipt. For a prepared device-local model store, pass
`--dart-define=OCR_MODEL_ROOT=<store-root>` to skip model downloads. The root must
contain the verified `current.json` and bundle directory, not loose ONNX files.

For the host process boundary, run `flutter test test/features/publication_date_recognition/publication_process_recovery_test.dart --dart-define=OCR_PROCESS_RECOVERY=true` from `app/`, with the host Rust library built. The controller kills a child test process only after a real OCR request and its Running report have been persisted. A fresh child verifies Interrupted state, no implicit resume or metadata write, and preservation of the original attempt when retry is explicitly requested. This test uses synthetic resources and transport availability, not model inference; it does not establish mobile operating-system lifecycle behavior.

For actual mobile foreground/background callbacks, the opt-in integration target
`integration_test/publication_ocr_lifecycle_test.dart` accepts
`--dart-define=OCR_OS_LIFECYCLE=true` and an optional device-local `OCR_MODEL_ROOT`.
After the console marker `OCR_LIFECYCLE_BACKGROUND_READY`, background the running
app and reopen the same Activity without force-stop or reinstall. On Android,
use `adb shell input keyevent KEYCODE_HOME`, then
`adb shell am start -n com.zoti321.hentailibrary/.MainActivity`.
The test requires observed `paused` then `resumed` callbacks. It holds the first
real OCR response at the transport boundary during this interval, then explicitly
cancels, retries two Pages and checks the persisted attempt and unchanged date/lock.
`OCR_LIFECYCLE_COMPLETE` records observed states. The held response avoids a fast
device finishing before host actions; this is not evidence of uninterrupted
background inference, process-death recovery or a 16 KiB device. Missing host
actions time out rather than synthesizing lifecycle events. Merely adding this
target does not establish a platform pass; retain actual logs with issue evidence.

For a fresh-process prepared-offline check, build
`integration_test/publication_ocr_offline_restart_test.dart` once with
`OCR_OFFLINE_RESTART=true` and
`INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false`. Install once and launch
directly. The first launch records `prepared.json` and `result.json` under
application support `ocr-offline-restart-acceptance` after models verify.
Force-stop the test app, disable device networks, record the actual routing and
connectivity state, create `verify-offline` in that artifact directory and relaunch
the same APK without reinstalling. The second process requires a different PID
and identical runtime/model provenance, performs no setup, denies Dart HTTP client
creation and runs real OCR plus a report on isolated synthetic resources.
Read `result.json` for `PASSED` or `FAILED`; host network-state evidence is
required alongside it. File/control markers alone are not offline proof, and a
missing prepared bundle must fail rather than download during verification.

For actual mobile task/report recovery across process death, build
`integration_test/publication_ocr_process_death_test.dart` once with
`OCR_PROCESS_DEATH=true` and
`INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false`, then install once.
The first launch prepares models, recognizes an explicit first-publication Page
and commits its date through the production automatic workflow. It then starts
a second Comic task and holds its outstanding OCR request. After the durable
`OCR_PROCESS_DEATH_READY_TO_KILL` marker, force-stop the app, create
`verify-recovery` under application support `ocr-process-death-acceptance` and
relaunch the same APK without reinstalling. The second process opens the same
isolated database through production initialization, verifies `Interrupted`
state, preserved completed date/lock/receipt and no automatic resume, then
explicitly retries the unfinished Comic with actual OCR. The original attempt
must remain unchanged, and confirmation keeps the retried date empty. Inspect
`result.json` for `PASSED`/`FAILED` and retain host force-stop/PID evidence.
The held request is a controlled transport boundary, not a claim that the OS
killed a native inference call. This target does not establish offline isolation
or Apple runtime success; those require their separate host/platform evidence.

The Rust `publication_date_workflow` tests own recognition-to-embedding correctness. Drain initial Library opt-in work before measuring recognition effects: an existing writeback status alone does not prove recognition scheduled a write. Report creation and rejection must preserve the source and completed writeback status. Acceptance must schedule the ordinary executor, round-trip the accepted date through Resource metadata, preserve Page bytes and avoid new work when the same decision is replayed.

Synthetic Chinese/Japanese, first/reprint, vertical and rotated Page fixtures under `app/test/fixtures/publication_ocr/` are CC0. Regenerate on Windows with `app/tool/generate_ocr_fixtures.ps1`; the script uses installed fonts but does not redistribute font binaries. Keep generated inputs fixed when comparing runtimes. The native test has six unique inputs: one generated English image and five PNG fixtures. It prints raw observations, elapsed time and process RSS; RSS includes the Flutter test process and is not isolated native peak memory. Archive per-platform evidence with the issue/PR, recording CPU/device, OS, actual runtime version, native package sizes, offline behavior and failures. Expand the corpus with skew, low-resolution, partial/conflicting/no-date samples before making recall or false-positive claims. Six synthetic positives are not broad production-quality validation.
