# ADR-0086: Remove Healthy mode end to end

## Status

Accepted (2026-12-12). Implemented by #518 child tickets on `codex/integration/dev`.

## Context

Issue #518 originally proposed completing Healthy mode filtering in Library browsing, search and Reading history. The current implementation instead connects the preference to Settings and Media/resource analysis. ADR-0082 records this discrepancy and assigns the preference to `library_browse`.

The maintainer chose removal rather than completing the global policy. Content rating and explicit Tab age-restriction filters are independent concepts and remain supported.

## Decision

- Remove the global Healthy mode feature throughout UI, preferences, persistence access, migration, query consumers, dedicated Dart/FRB/Rust contracts and predicates, generated bindings, examples and current documentation.
- Do not replace removal with a hidden switch or an always-true argument. Remove the dedicated Media/resource-analysis filtering capability at its source.
- Provide no backward-compatibility handling: no legacy-key migration or cleanup, compatibility wrapper, or preference restoration. Existing stored keys can remain inert; application code no longer consumes them.
- Preserve Content rating, explicit Tab age-restriction filtering and their independent consumers, including Home and Author queries. Generic rating filters must not be removed merely because they share parameter names with Media queries.
- Preserve query-specific constraints, including Library scope, Comic trash exclusion and the unknown-rating requirement of Needs metadata.
- Use static residual searches, Dart analysis and Rust compilation as the focused verification. Do not introduce new behavior-acceptance tests or a manual acceptance workflow. Existing CI requirements remain in force.

## Consequences

- The application no longer offers or maintains a global Healthy mode policy.
- Media and resource-analysis queries no longer exclude resources because of this retired policy.
- Existing users receive no preservation or cleanup of their former Healthy mode preference.
- Removal crosses generated API contracts and requires coordinated regeneration. Static checks identify references and signature mismatches but do not establish all runtime behavior.

## Relations

- Supersedes ADR-0082's Healthy mode ownership, migration and Settings-composition decisions only; its other owner preferences remain unchanged.
- Supersedes the Healthy mode filtering requirements in ADR-0058 and ADR-0070; their remaining query and resource-analysis rules continue to apply.
- Historical ADRs remain intact. Update current engineering guidance and remove the retired glossary entry when implementing #518.
