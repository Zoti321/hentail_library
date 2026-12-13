---
name: flutter-apply-architecture-best-practices
description: Apply this repository's Flutter feature architecture when changing app structure or module boundaries.
metadata:
  model: models/gemini-3.1-pro-preview
  last_modified: Tue, 21 Apr 2026 20:11:20 GMT
---

# Flutter architecture in this repository

For layer placement, public APIs, composition, and product seams, use [cross-feature collaboration](../../../docs/engineering/cross-feature-collaboration.md), relevant ADRs, and the domain terms in [GLOSSARY](../../../GLOSSARY.md).

Architecture constraints are checked by `app/test/architecture/`, `app/test/project_layout_test.dart`, and the hard-test manifest in `app/test/gate/manifest.txt`. Read the relevant checks before changing a boundary, and update them with an intentional contract change.

Follow the existing feature's layer and state-management conventions. Do not import a generic Flutter architecture template into this repository.
