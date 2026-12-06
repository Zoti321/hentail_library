# Domain naming

Authority: [GLOSSARY](../../GLOSSARY.md) nouns and the types under `features/*/domain/` and `shared/domain/`. This guide only fixes naming templates and Reader disambiguation (ADR-0038/0050/0061). Layout and dependency direction live in architecture/gate tests — see [cross-feature-collaboration.md](cross-feature-collaboration.md). Distillation tiers: [domain-distillation.md](domain-distillation.md).

## Core Domain vs `core/` packages

**Core Domain** means Catalog Core or Read Core (product distinctiveness). It is not a directory name.

| Path | Use that name for |
|------|-------------------|
| Rust `core/` | Cargo workspace / FRB implementation |
| Dart `app/lib/core/` | Product-independent pure Dart utilities (Generic tier, ADR-0052) |

When discussing Distillation, say Catalog Core, Read Core, Supporting, or Generic — not “the core package.”

## Templates

Keep the file name aligned with its main type.

- Entity/aggregate projection: the domain noun, `{aggregate}.dart`.
- Value object: `{Name}`, under `value_objects/`; validate invariants at construction.
- Repository interface: `{Name}Repository`, `{name}_repository.dart`.
- Domain service: `{Name}DomainService`, `{name}_domain_service.dart`.
- Specification: `{Name}Specification`, `{name}_specification.dart`; pure static rules may use an abstract final class.
- Strategy: an enum plus pure functions, `{name}_strategy.dart`.
- Domain exception: `{Context}Exception`, `{context}_exceptions.dart`, based on `shared/domain/exceptions/domain_exception.dart`.
- Domain event family: sealed `{Context}Event`, `{context}_events.dart`, under `shared/domain/events/` (ADR-0039).
- Metadata draft contour (Comic/Series/Artwork/Image set; Library edit via `LocalLibrary.formDiffAgainst`; Author via `AuthorDetail.editDiffAgainst`): the projection owns `applyMetadataDraft` / `metadataDiffAgainst` / `editDiffAgainst` (or `formDiffAgainst` for Library records); `*MetadataForm` / `LibraryForm` / `AuthorDetailEditForm` keep UI edit ops, field-level `validate`/`prepare`, and `normalized` only. Application use cases orchestrate persistence from the entity diff and do not recompute it. Comic description clear uses `clearDescription` (adapter maps wire empty-string sentinel). Bulk Comic metadata draft lives in `comic/domain/bulk_metadata_edit_session.dart` with `validate` / `buildPatch`. Image set name change omits a separate `nameLocked` patch (Core write-name auto-locks).

New types belong to the feature owner. Comic/Series projection entities do not move Rust's transaction boundary into Dart — see [rust-write-semantics.md](rust-write-semantics.md). FRB mapping stays in owner infrastructure. Application errors (`shared/application/errors/`) are distinct from domain invariant failures; adapters map technical failures without discarding cause/stack. Concrete use-case orchestration belongs to `application/`, not a domain service.

Author detail edits use the `comic_metadata` application use case to prepare the draft, consume `AuthorDetail.editDiffAgainst`, check name conflicts for feedback, and call the repository's single-transaction edit. Rust remains authoritative for uniqueness at commit. Browse presentation submits the form and pending URL and maps the typed result to UI feedback; accepted edits survive presentation disposal.

## Reader

The product module is `features/reader/`. A **Read session** is its domain lifecycle, not a module name.

| Prefix | Use for |
|--------|---------|
| `ReadSession*` | Session entities, values, capabilities, subjects, rules and application services |
| `Reader*` / `NativeReader*` | Comic resource payloads, native contracts and UI |

Rules:

- Do not use `comicId` for an Image set session key in new APIs (`sessionKey` is opaque cache identity). Enforced in part by `app/test/architecture/reader_no_image_set_string_protocol_test.dart`.
- `ReadSessionCapabilities` is the only catalog-kind branch for shared vs Comic-only features (ADR-0061). Views read capabilities; they do not branch on catalog kind or call application services directly.
- `ReadSession.updatePage` asserts with `comic.pageCount` via `ReadSessionPageIndex.tryParse` (same as construction); when `pageCount <= 0`, only the 1-based lower bound is enforced.
- `ReadSession` measures foreground intervals with monotonic `Duration` clock readings. `ManageReadSessionUseCase` uses a Stopwatch by default and keeps its wall clock only for persisted `lastReadTime`. Pausing always stops the interval; a malformed negative interval contributes zero without reducing accrued Reading duration.
- Route-only input (`OpenReaderArgs` for Comic) is not a session entity. Image set uses `ReadSessionSource` / route context.
- Cross-feature Comic launch: AppNavigator + Reader public `openReader`. Image set: `ReaderPage.forSource` on a stacked route (ADR-0050).
- `ManageReadSessionUseCase.prepareImageSetSwitch` closes the current Image set session and returns a new `ImageSetReadSessionSource` (no `OpenReaderArgs`, no progress writes).
- Do not disguise Image set as `ReaderComicRef`. Do not add another main Controller/Facade/Coordinator chain beside the existing ViewModel/notifiers.
