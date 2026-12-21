# Installation and upgrade acceptance

`.github/workflows/install-upgrade.yml` validates actual desktop packages on
disposable GitHub-hosted runners. It does not publish a release, change the app's
UI/UX, or dispatch another workflow. It has read-only repository permissions and
must never run installers on self-hosted runners or a developer's daily profile.

## Automatic triggers and provenance

- Relevant pushes to `main` and the existing `codex/integration/dev` integration
  branch run acceptance automatically. There is no manual dispatch entry point.
- The weekly schedule is Sunday 19:30 UTC and runs only from the default branch.
  Merge the workflow into that branch before expecting scheduled results.
- The baseline is pinned to the actual published `v0.4.0` release assets. A failed
  download is a failure, not permission to rebuild or substitute the old package.
- Candidates are built from the checked-out workflow commit. `0.4.1+4001` is a
  local acceptance version, not a published release. Update the baseline asset
  names, version and fixtures together when moving the baseline forward.
- Candidate build jobs are separate from install jobs. Each fresh/upgrade job
  gets a new hosted VM, avoiding compiler artifacts and pre-existing app profiles.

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

## Android signing preflight

The Android job verifies the actual published APK with Android SDK `apksigner`
and compares its public signing certificate with the certificate exported from
the configured release keystore. It uses the same `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets as Release. Private
keystore material stays outside uploaded evidence in the disposable runner's
temporary directory. Never paste signing secrets into issues or logs.

Missing secrets, a mismatch or multiple APK signers fail explicitly. There is no
debug-signing fallback, baseline re-signing, uninstall or data-clear workaround.
This is only a preflight: it does not prove private-key usability for APK signing,
emulator compatibility, Android data preservation or signing-lineage rotation.
Once the old signing identity is available, add a separately reported real
candidate build plus emulator install/upgrade test. Do not label this preflight
as completed Android installation acceptance.

## Evidence and remaining manual scope

Always-uploaded artifacts retain reports, install/startup logs, before/after
snapshots, differences and the synthetic app profile for 14 days. Failures are
included in the job summary; the final report fails if a required job fails or is
skipped. No personal library data is used. SHA-256 values identify artifacts and
detect accidental changes; they are not an authenticity guarantee.

These checks do not cover all historic schemas, every user catalog, native icon
appearance, motion/aesthetic approval, desktop file associations, macOS/iOS
installation, UI backup restore, or Android emulator upgrades. Keep those issue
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
