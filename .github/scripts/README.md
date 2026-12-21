# CI scripts

Used only by GitHub Actions workflows (`gate.yml`, `nightly.yml`, `release.yml`, `install-upgrade.yml`). Not a local developer entrypoint.

- `run-gate.sh` — PR Gate / Release verify steps
- `run-rust-coverage.sh` — Nightly rust coverage
- `run-rust-fuzz.sh` — Nightly timed fuzz
- `run-rust-miri.sh` — Nightly filtered Miri
- `acceptance/` — Windows/Linux/macOS package upgrades, signed Android emulator upgrades, and explicitly source-rebuilt iOS simulator migrations; see [scope and safety](../../docs/engineering/install-upgrade-acceptance.md).
