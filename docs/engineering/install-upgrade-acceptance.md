# Installation and upgrade acceptance

`.github/workflows/install-upgrade.yml` validates native packages and simulator migrations on
disposable GitHub-hosted runners. It does not publish a release, change the app's
UI/UX, or dispatch another workflow. It has read-only repository permissions and
must never run installers on self-hosted runners or a developer's daily profile.

## Automatic triggers and provenance

Fresh installation and upgrade checks share one workflow file and one final
report. Multiple entries in the Actions history are executions of that workflow,
not separate installation and upgrade workflows. The run title identifies the
branch and candidate commit. The final report lists every matrix job, its failed
step and its log link, and retains the raw current-attempt job results alongside
`acceptance-summary.md` in the `acceptance-report` artifact. Repository Actions
read permission is used only to collect those results.

- Relevant pushes to `main` and the existing `codex/integration/dev` integration
  branch run acceptance automatically. There is no manual dispatch entry point.
- The weekly schedule is Sunday 19:30 UTC and runs only from the default branch.
  Merge the workflow into that branch before expecting scheduled results.
- Desktop and Android baselines use actual published `v0.4.0` release assets.
  A failed download is a failure, not permission to substitute an old package.
  iOS is a separately labelled source-rebuilt simulator migration, detailed below.
- Candidates are built from the checked-out workflow commit. `0.4.1+4001` is a
  local acceptance version, not a published release. Update the baseline asset
  names, version and fixtures together when moving the baseline forward.
- Candidate build jobs are separate from install jobs. Each fresh/upgrade job
  gets a new hosted VM, avoiding compiler artifacts and pre-existing app profiles.

The Android SDK setup explicitly requests platform-tools and build-tools rather
than the removed legacy tools package. Dart code generation excludes the single
path-skill example contract file that imports examples outside the Dart package;
its normal Dart test remains enabled. This avoids treating the repository's
hidden skill directory as a Dart dependency package during code generation.
Only application Dart source roots are included; native platform plugin symlinks,
build outputs and tool caches are not code-generation inputs.

## Desktop matrix

Linux builds a Release bundle and Windows compiles the actual Inno Setup
installer. Linux uses Xvfb with a private D-Bus session and HOME/XDG directories.
Windows uses the disposable runner's real profile and installs silently into a
unique directory, retaining the production AppId and application support path.
The harness refuses an existing data profile and never clears data or uninstalls
an old version to make an upgrade pass.

Fresh jobs install the candidate, wait for a new database-initialization log,
then check an empty catalog, SQLite integrity and foreign keys. They restart the
application and repeat the checks. Windows additionally verifies the uninstall
registry identity, Eromi display name, install location, new shortcuts and absence
of legacy owned shortcut names.
The installer does not reuse the previous Start Menu group, so an upgrade cannot
silently recreate the old brand group after removing its legacy shortcut.

Upgrade jobs install and launch the real old release first. The harness inserts
synthetic comics, image sets, metadata, author/tag associations, reading progress
and settings into that old schema. It then launches the old executable again and
requires a genuine automatic backup containing the synthetic comic. This is
script-seeded data accepted by the real old app, not a claim of UI-driven setup.
The candidate overwrites the same installation, without replacing the profile.
After two launches, checks compare every original field and row in ten business
tables, settings, the scoped sort migration and original backup digests. Added
schema columns are allowed; losing an original column or record is not.

## Android signing gate and emulator acceptance

The Android job verifies the actual published APK with Android SDK `apksigner`
and compares its public signing certificate with the certificate exported from
the configured release keystore. It uses the same `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets as Release. Private
keystore material stays outside uploaded evidence in the disposable runner's
temporary directory. Never paste signing secrets into issues or logs.

Missing secrets, a mismatch or multiple APK signers fail explicitly. There is no
debug-signing fallback, baseline re-signing, uninstall or data-clear workaround.
The preflight alone does not prove private-key usability, emulator compatibility,
data preservation or signing-lineage rotation. Only after it passes does the
candidate build use all four Release signing secrets, including
`ANDROID_KEY_PASSWORD`. Missing values fail before Gradle can fall back to debug
signing. The candidate contains arm64 and x86_64 ABIs.

Separate fresh/upgrade jobs use a disposable API 35 Google APIs x86_64 emulator.
The upgrade baseline remains the published arm64 APK. If the system image cannot
execute that ABI, installation or startup fails explicitly; no source-rebuilt or
re-signed APK is substituted. Missing matching signing secrets block the build
and emulator jobs, and the final report fails rather than treating skips as a
pass.

The harness requires emulator root to seed and inspect synthetic release-app
data. It uses `adb install -r` without uninstalling or clearing package data.
After stopping the app, it pulls the private files and native XML preferences,
seeds the old schema, checkpoints SQLite and pushes the modified synthetic
database with the app's original file owner. Only this disposable emulator is
modified. The real old APK must generate a backup containing the sample before
upgrade. Candidate startup and a cold app restart then check the same ten tables,
settings, sort migration and backups. This is emulator evidence, not physical
device, Play Store, signing-key rotation, or Android 16 KiB-page compatibility
acceptance. Root access is for fixture setup, not bypassing APK signature checks.

## macOS published DMG acceptance

The Apple candidate job packages a Release app into a DMG using the same packaging
operation as Release. Independent fresh/upgrade jobs mount the DMG read-only,
copy the app to a unique install location, and start its native executable. For
an upgrade, the actual published v0.4.0 DMG is installed first. When replacing an
app bundle, the old bundle is moved aside inside the temporary workspace instead
of merging stale bundle files or deleting directories; the install path remains
unchanged and the user's data container is untouched.

The bundle identifier must remain `com.zoti321.hentailibrary` and the candidate's
display name must be Eromi. The harness detects the real Application Support
namespace, uses native UserDefaults via `defaults` rather than a synthetic Linux
JSON preferences file, and checks its relative data path across upgrade. Existing
native profiles are rejected. No Gatekeeper, signing, quarantine or sandbox
protection is disabled, and the published app is not re-signed. An incompatible
CPU architecture or sandbox/signing failure is a failed acceptance, not a reason
to replace the baseline with a source build. This does not certify notarization,
Finder drag/drop behavior, Launchpad appearance, or both CPU architectures.

## iOS simulator migration acceptance

The published unsigned iOS ZIP contains a device app and cannot be installed in
a simulator. This workflow deliberately does not pretend otherwise. A separate
job checks out `v0.4.0` and rebuilds a debug simulator app. Its artifact records
the source tag and commit; the acceptance job verifies the commit against that
tag before installation. The current commit is built independently for the
simulator as well.

Fresh and upgrade jobs create their own iPhone simulator, install with `simctl`,
and locate the actual app data container. Simulator shutdown flushes UserDefaults
before native plist seeding or inspection, and the device is booted again before
every launch. Installation of the candidate never uninstalls the baseline app.
The old source-built app must export a seeded backup; the current app must retain
the original records, settings, scoped sort and backups over two launches.
Device-only bundles are rejected as simulator inputs.

Reports label this as source-rebuilt simulator migration, not a published package
upgrade. Signed physical-device installation, provisioning, TestFlight/App Store
upgrade, Keychain/access-group continuity, production entitlements and release
mode are still unverified. Keep those issue checklist items open.

## Evidence and remaining manual scope

Android preflight checks all four signing secrets, including the private-key
password, before starting the candidate build. Missing original release signing
material must be supplied by a repository maintainer; never substitute a new
key, uninstall the baseline, or mark skipped Android jobs as passed.

The iOS dependency resolver currently requests the upstream ONNX Runtime 1.15.1
CocoaPods C and Objective-C archives. If those pinned archives return HTTP 404,
both source-built simulator inputs are blocked before installation. Restore a
verified copy of the exact upstream archives through an approved source before
claiming acceptance. Do not silently upgrade only the baseline's native runtime
or use a device framework in the simulator to make this check green.

Always-uploaded artifacts retain reports, install/startup logs, before/after
snapshots, differences and the synthetic app profile for 14 days. Failures are
included in the job summary; the final report fails if a required job fails or is
skipped. No personal library data is used. SHA-256 values identify artifacts and
detect accidental changes; they are not an authenticity guarantee.

These checks do not cover all historic schemas, every user catalog, native icon
appearance, motion/aesthetic approval, desktop file associations, physical-device
iOS/Android installation, store-delivered upgrades, or UI backup restore. Keep those issue
checklists open until separately evidenced. Existing UI/UX and motion remain the
approved baseline under #728.

## Local harness tests

Run only the non-installing tests locally:

```sh
python -m unittest discover -s scripts -p test_install_upgrade_acceptance.py -v
```

The production harness itself is restricted to GitHub-hosted runners. Never set
environment flags locally to bypass that guard. No workflow is manually started
as part of implementation or validation.
