# Eromi

Flutter lives in `app/`; Rust and FRB live in `core/`. Work in the current clone and branch; create a branch or worktree only with explicit user permission. Public brand is **Eromi** (formerly Hentai Library); Dart packages and first-party artifacts use Eromi names. Repository identity, installed-app identifiers and App data profiles stay unchanged; see ADR-0094.

## Start here

- Product/setup: [README.md](README.md). Contributor workflow and documentation map: [CONTRIBUTING.md](CONTRIBUTING.md).
- Domain vocabulary and historical decisions: [GLOSSARY.md](GLOSSARY.md) and [ADR index](docs/adr/README.md).
- Current procedures and task-specific guidance: [engineering guide index](docs/engineering/README.md).
- Executable constraints are authoritative in `app/test/`, `app/analysis_options.yaml`, package manifests, and GitHub workflows.

## Documentation

Write agent instructions, engineering guides and GLOSSARY in English. Keep README files and CONTRIBUTING in Simplified Chinese. Preserve historical ADR decisions; add a superseding decision when behavior changes. Keep current procedures in engineering guides and task history in issues/PRs.

## File removal

Remove only one explicitly named file at a time. Recursive or bulk deletion is prohibited. If cleanup requires multiple deletions, stop that operation and ask the user to delete the files manually unless the user explicitly authorizes an exception.
