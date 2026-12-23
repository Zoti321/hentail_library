# CI scripts

Used only by GitHub Actions workflows (`gate.yml`, `nightly.yml`, `release.yml`, `install-upgrade.yml`). Not a local developer entrypoint.

- `run-gate.sh` — PR Gate / Release verify steps
- `run-rust-coverage.sh` — Nightly rust coverage
- `run-rust-fuzz.sh` — Nightly timed fuzz
- `run-rust-miri.sh` — Nightly filtered Miri
- `acceptance/` — Windows/Linux/macOS package upgrades and explicitly source-rebuilt Android/iOS data migrations; Android uses a disposable shared test key, not Release secrets. See [scope and safety](../../docs/engineering/install-upgrade-acceptance.md).
