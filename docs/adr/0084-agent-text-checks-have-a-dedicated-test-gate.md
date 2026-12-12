# ADR-0084: Agent-facing text checks have a dedicated test gate

## Status

Accepted (2026-12-11)

## Context

The agent-text reference checker, source-bound review validator and their Python regression tests were running inside `gate-dart-static`. ADR-0018 says a `static` job must not run tests. The checks also need to remain part of the release verification path.

## Decision

- Extend ADR-0018's domain list with `agent` for agent-facing text integrity checks.
- Add `gate-agent-test`, routed through `.github/scripts/run-gate.sh agent-test`. It checks Markdown references and semantic-review records, then runs the audit-tool and gate-workflow regression tests.
- Keep `gate-dart-static` limited to Dart formatting and analysis. `gate-dart-test` continues to use `app/test/gate/manifest.txt` as its only test-path source.
- Include the agent-text checks in `run-gate.sh all`, which is the command used by Release verification. These remain CI-only checks.

## Consequences

- The Dart static job matches its name and the test-tier naming rule.
- Agent-facing reference and audit regressions fail the PR gate independently of Flutter tooling.
- The release verification path runs the same agent-text checks as the PR gate.

## Relations

- Extends ADR-0018's domain taxonomy and gate topology only for the agent-text job. All other test-seam and tier decisions remain unchanged.
