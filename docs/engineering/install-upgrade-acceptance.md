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

- Acceptance runs only by manual `workflow_dispatch` or the weekly Sunday
  19:30 UTC schedule on the default branch. Branch pushes and pull requests do
  not start native builds or installer matrices. Select the candidate ref when
  dispatching manually; the workflow never publishes a release.
- The workflow is named `Acceptance`; job labels use `Acceptance / <operation>`.
  It is diagnostic and is not a required merge check.
- Desktop baselines use actual published `v0.4.0` release assets.
  A failed download is a failure, not permission to substitute an old package.
  Android and iOS are explicitly source-rebuilt data migrations, detailed below.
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
fresh default Program Files/Eromi directory or a custom baseline directory on upgrade,
retaining the production AppId and application support path. The candidate installer
is invoked without /DIR so fresh defaults and UsePreviousAppDir are exercised.
The harness refuses an existing data profile and never clears data or uninstalls
an old version to make an upgrade pass.

Fresh jobs install the candidate, wait for a new database-initialization log,
then check an empty catalog, SQLite integrity and foreign keys. They restart the
application and repeat the checks. Windows additionally verifies the uninstall
registry identity, Eromi display name, install location, new shortcuts and absence
of legacy owned shortcut names.
The installer explicitly sets `UninstallDisplayName` to Eromi; otherwise Inno
Setup adds the version to the registry display name. Linux acceptance installs
EGL and Mesa software rendering drivers as well as GTK and GLU on the clean VM.
The installer does not reuse the previous Start Menu group, so an upgrade cannot
silently recreate the old brand group after removing its legacy shortcut.

Upgrade jobs install and launch the real old release first. The harness inserts
synthetic comics, image sets, metadata, author/tag associations, reading progress
and settings into that old schema. It then launches the old executable again and
requires a genuine automatic backup containing the synthetic comic. This is
script-seeded data accepted by the real old app, not a claim of UI-driven setup.
The candidate overwrites the same installation, without replacing the profile.
The baseline launches hentai_library; the candidate launches eromi (with .exe on
Windows). Candidate bundles require the renamed eromi_flutter native library.
Windows acceptance rejects legacy hentai_library.exe and hentai_flutter.dll files
after installation. See [ADR-0094](../adr/0094-eromi-artifacts-with-stable-install-identity.md).
After two launches, checks compare every original field and row in ten business
tables, settings, the scoped sort migration and original backup digests. Added
schema columns are allowed; losing an original column or record is not.

## Android old-source data migration acceptance

Android acceptance no longer requires the lost published-APK signing key or any
Release signing secrets. One hosted build job checks out pinned `v0.4.0` source
in a separate directory and builds it alongside the current commit. Both Release
APKs target x86_64 and use one randomly generated, seven-day, migration-only test
key. The key and password remain in the disposable runner; artifacts contain only
APKs and public provenance, never key.properties or the private key. The key is
not a production signing identity and is not retained for future releases.

The baseline's application, schema, preferences and native dependencies are not
patched. Only explicit test signing configuration is added. Both APK signatures
are verified with apksigner and must match. Provenance records the pinned old tag
and commit, current commit, both APK hashes and public test certificate hash.
Acceptance verifies the artifacts against that record and the fetched release
tag before touching the emulator.

Separate fresh/upgrade jobs use a disposable API 35 Google APIs x86_64 emulator.
The harness installs the old-source APK, seeds synthetic records in its actual
schema and native XML preferences, then requires the old app to read those data
and generate a genuine metadata backup. It installs the candidate with adb
install -r, without uninstalling or clearing data. Two candidate launches must
preserve all ten business tables, metadata, reading progress, settings, scoped
sort, backup digests and access to the original sample media. Root is used only
for fixture setup and inspection, not to bypass signature checks.

This proves the tested old-source profile can migrate under a shared test
identity. It does NOT prove that a new production key can update the actual
published v0.4.0 APK. Existing users with an incompatible signing identity still
need a separately supported export/import or other migration path; this workflow
does not certify that user-facing path. Physical devices, Play Store delivery,
signing-key rotation and every historical schema remain outside this check.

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

Android acceptance is limited to old-source data migration, as described above;
the original published signing key is not a requirement for this scope.

The iOS dependency resolver currently requests the upstream ONNX Runtime 1.15.1
CocoaPods C and Objective-C archives. If those pinned archives return HTTP 404,
the affected simulator build is blocked before installation. Restore a
verified copy of the exact upstream archives through an approved source before
claiming acceptance. Do not silently upgrade only the baseline's native runtime
or use a device framework in the simulator to make this check green.

Always-uploaded artifacts retain reports, install/startup logs, before/after
snapshots, differences and the synthetic app profile for 14 days. Failures are
accompanied on Apple by per-launch process status; macOS also collects process
system logs and available app crash reports created since the launch. Diagnostic
collection errors do not replace the original acceptance failure. Android shell
arguments are quoted for the device shell, including media paths with spaces.
Failures are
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
environment flags locally to bypass that guard. Dispatch on a GitHub-hosted runner when native validation is needed; local
harness tests do not establish native installation or upgrade acceptance.
