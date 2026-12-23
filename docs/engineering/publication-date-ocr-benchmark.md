# Publication date OCR benchmark

Use the existing synthetic corpus and Python tooling in `scripts/ocr_benchmark/`.
The opt-in Flutter target is `app/integration_test/publication_ocr_benchmark_test.dart`.
It runs `OfflineOcrEngine` and the production Rust report/classification pipeline,
with isolated temporary Library data, one page per Comic and confirmation enabled.
It never accepts candidates or changes an installed user's Library. It is not a
plain Dart CLI: Flutter image decoding, platform plugins and FRB require a real
Flutter integration target. Benchmark implementation is not measurement evidence.

## Freeze the inputs

Generate the corpus once using the documented pinned Pillow version and a legally
available CJK font (see the [script README](../../scripts/ocr_benchmark/README.md)).
Inspect rendered glyphs, especially vertical Japanese, before freezing the corpus.
The MIT synthetic text and its semantic oracle are tracked in `corpus.json`;
fonts and rendered images are not redistributed. The corpus includes an email
with date-shaped digits, no-date text, partial dates, invalid dates, translation
and printing confounders as well as positive layout samples. Corpus changes require
a new render: the scorer rejects an old corpus hash.

Copy exactly the same PNG bytes and `images.json` to every device/backend. Never
rerender per platform or copy oracle text into observations. The runner verifies
each image hash and the scorer verifies the corpus and manifest hashes plus the
complete sample/repetition set. Private user images, EPUB metadata dates and local
application databases are not benchmark inputs.

Prepare the pinned models separately using the normal application's explicit
model setup. `OCR_BENCH_MODELS` points to a model-store root containing `current.json`
and the verified `bundle-*` directory, **not** a directory of loose ONNX files.
The runner does not download models and rejects Dart HTTP client creation while
measuring. This is a guard against accidental setup traffic, not proof of OS-wide
network isolation. Models, image files and FRB runtime must be available on the
target device before starting.

## Run explicitly when measurements are authorized

From `app/`, select the existing real native device target. Example PowerShell
arguments below describe a Windows run; replace all paths and labels with actual
values. No Watch or ordinary unit-test invocation starts this benchmark.

```powershell
flutter test integration_test/publication_ocr_benchmark_test.dart -d windows `
  --dart-define=OCR_BENCHMARK=true `
  --dart-define=OCR_BENCH_IMAGES=C:/Temp/eromi-corpus/images.json `
  --dart-define=OCR_BENCH_MODELS=C:/Temp/eromi-prepared-model-store `
  --dart-define=OCR_BENCH_OUTPUT=C:/Temp/eromi-windows-run-01.json `
  --dart-define=OCR_BENCH_DEVICE="CPU model; RAM; power mode; background load" `
  --dart-define=OCR_BENCH_REVISION="exact Git revision and dirty-state description" `
  --dart-define=OCR_BENCH_BUILD="Flutter version; debug/profile/release; native build details" `
  --dart-define=OCR_BENCH_WARM_REPEATS=3
```

Paths are device-local. On Android/iOS, stage assets in an accessible application
sandbox and retrieve the output artifact with the platform's development tools;
a host `C:/Temp` path is not a mobile path. Use the same build mode, model hashes,
input bytes, page budget and repetition count for controlled comparisons. Native
libraries must match the checkout's generated FRB bindings. Record device CPU,
RAM, OS/API, power/thermal conditions and background load in the device label and
accompanying measurement note. Do not compare a debug desktop run to a mobile
release build as evidence of a backend speedup.

Output must be new and outside the checkout; the runner refuses an existing file.
The isolated input copies/reports remain in the system temporary directory for
manual cleanup. It does not recursively delete data. Per-attempt exceptions become
failed records with actual elapsed time and diagnostic text; subsequent inputs
still run. Initialization failures retain unavailable runtime provenance, not a
guessed version. Corpus staging or Rust database setup failures abort the run;
keep that console failure separately. A missing/partial corpus is not scoreable.

## Interpret measurements

Each sample gets a new engine/worker, one `cold_worker` observation, then the
configured number of `warm_worker` observations in manifest order. The worker is
disposed before the next sample. Cold means new isolate/native sessions: it does
not mean a restarted application or flushed OS file cache. Rust DB/report state
and process allocation history remain. Do not infer process startup or first-use
download latency from this metric. Use a fresh process for each independent run
and alternate backend/run order when studying thermal or cache effects.

Readiness time includes model hash verification and worker initialization. Request
latency includes production task creation, readiness checks, page loading, OCR and
Rust report generation; it excludes initial corpus staging, model preparation and
database scanning. Per-stage microseconds come directly from `engine.lastTimings`;
they do not necessarily sum to end-to-end wall time. Raw observations retain OCR
text, candidate dates/statuses, warnings, blockers and execution/extraction status.
Each completed attempt also retains its raw production Rust report, including
OCR observations, provenance, source regions and transforms. These artifacts may
contain text and device-local paths and must remain in the authorized location.
Failed attempts have null stage/readiness times when the stage did not complete;
their wall-time includes attempted readiness and is labeled separately in scoring.

Memory records sample every 20 ms plus request endpoints. Linux and Android read
`VmRSS` from `/proc/self/status`, converting its kernel `kB` field to bytes by
multiplying by 1024. Other platforms use `ProcessInfo.currentRss`. Each record
exports `measurement_source`, unavailable sample count and diagnostic text;
unavailable values stay null rather than becoming zero or silently switching
sources. Scores retain unavailable-record counts separately from recognition
failures and omit null values from memory distributions.
They describe the **whole Flutter process**, including VM, native sessions, Rust
and image/report allocations. Sampling can miss transient peaks and is delayed by
blocked Dart execution. It is neither native-only memory nor an OS-certified peak;
baseline and endpoint are retained to expose process growth. For a memory limit
decision, collect an external platform profiler trace and record its scope.

The source matters on Android x86_64 16 KiB emulation. [Dart 3.13.7's Linux/Android
implementation](https://github.com/dart-lang/sdk/blob/3.13.7/runtime/bin/process_linux.cc#L913-L928)
multiplies `/proc/self/statm` resident pages by `getpagesize()`.
[AOSP's kernel test correction](https://android.googlesource.com/platform/external/ltp/+/8591f6582fa0ac8cbf93ada274f0456e327af533)
documents that this emulator mode can report 16 KiB to userspace while retaining
4 KiB kernel pages. This can inflate that Dart RSS reading fourfold. The
[`/proc` interface documentation](https://man7.org/linux/man-pages/man5/proc_pid_statm.5.html)
also warns that fast RSS counters are approximate; reading a labelled `VmRSS`
field avoids the page-unit mismatch but does not make it an exact physical peak.

Preserve historical raw artifacts and annotate any affected RSS series as
unreliable; do not rewrite it or retroactively divide every value by four.
Recognition and latency records remain independently interpretable. A separately
recorded `/proc/<pid>/status` `VmHWM` describes the kernel-reported process-lifetime
RSS high-water mark, including setup and earlier work, not a per-input peak or
native-only memory measurement.

Runtime/backend/model provenance comes from the actual ready engine, with Dart/OS
versions and caller-supplied build/revision labels. Model byte size is the pinned
bundle's uncompressed size. Optional positive integer defines
`OCR_BENCH_PACKAGE_BYTES` and `OCR_BENCH_NATIVE_BYTES` attach separately measured
distribution sizes; absent values remain null. Use the companion
`scripts/ocr_benchmark/package_inventory.py` for package/native inventory and retain
its independent JSON record, for example:

```powershell
python scripts/ocr_benchmark/package_inventory.py C:/Temp/app.apk C:/Temp/eromi-prepared-model-store --output C:/Temp/eromi-package-inventory.json
```

APK compressed bytes, extracted libraries, installed
footprint and downloaded model bytes are different quantities; never add them as
if they shared a measurement scope.

## Score and compare

From the repository root:

```powershell
python scripts/ocr_benchmark/benchmark.py score --images C:/Temp/eromi-corpus/images.json --results C:/Temp/eromi-windows-run-01.json --output C:/Temp/eromi-windows-score-01.json
python scripts/ocr_benchmark/benchmark.py compare --images C:/Temp/eromi-corpus/images.json --left C:/Temp/eromi-windows-run-01.json --right C:/Temp/eromi-windows-run-02.json --output C:/Temp/eromi-comparison.json
```

Schema 1 remains supported by `score`. Schema 2 retains each repetition and scores
cold/warm groups separately: candidate hit/miss, unexpected non-excluded complete
candidate, automatic eligibility hit/unsafe fill, review-needed and execution
failure. `candidate_dates` excludes explicitly excluded candidates; the complete
candidate/status list remains in the raw artifact. Candidate-hit truth is the
oracle's complete first-publication date. An `unexpected_candidate` is a diagnostic
for review, not proof of unsafe writeback: ambiguous/secondary dates can be valid
review evidence. Optional oracle `candidate_dates` lists deliberately permitted
alternative review dates. The default allows only the oracle first date.

Automatic eligibility is Rust's assessment for the isolated empty, unlocked
snapshot; confirmation is still required and **no write is attempted**. Separate
this from candidate recall, warning-driven review and actual database writeback
acceptance. Character error rate uses existing NFKC/whitespace normalization and
can exceed one. Confidence is not calibrated across backends and is not scored as
a probability. Mean/nearest-rank P95 latency and sampled process RSS are descriptive
statistics of this run, not service-level guarantees.

`compare` rejects different image manifests, declared processing budgets or repeat
budgets. The runner exports numeric limits and rotation policies shared with the
production runtime (`OcrProcessingBudget`). Comparison pairs samples by ID/repetition. It preserves both score/provenance records and reports latency
deltas and semantic changes. Equal images alone do not control device load or
build mode; review those labels and per-sample differences before claiming gains.
No additional backend abstraction is required until an alternative exists: another
backend may export the same schema with honest provenance, measured fields and
the same production semantic classifier. Do not fabricate unavailable native
backend/Apple measurements. Store JSON locally or in an explicitly authorized
artifact location; do not commit OCR text or user material.
