# Glossary

Use these English terms in issues, PRs and code. Definitions describe product semantics; procedures belong in [engineering guides](docs/engineering/README.md), decisions in [ADRs](docs/adr/README.md), and user-facing capabilities in [README](README.md). Avoid entries identify misleading synonyms, not forbidden UI translations.

## Application and boundaries

**Eromi**: The public product name, formerly Hentai Library. A change of brand does not create a new installed application or a new App data profile.
_Avoid_: treating the former brand as a separate product.

**App data profile**: The local application data tree (database, preferences, logs and caches) tied to application identity. Release uses `default`; Debug/Profile use isolated `dev`. A profile is not a Library. ADR-0010.
_Avoid_: development Library, release Library, database environment.

**Application layer**: Optional pure Dart use-case orchestration in `features/*/application/`. It is unrelated to on-disk application data. ADR-0033/0051.
_Avoid_: application data directory, presentation/FRB logic in application.

**Domain Vision Statement**: The short product purpose that names what this software must get right: a trustworthy multi-Library catalog of Comics and Image sets, and reading those works with Page image fidelity in a unified Read session. Full wording and map: [domain-distillation.md](docs/engineering/domain-distillation.md).
_Avoid_: treating README feature lists or package trees as the vision statement.

**Core Domain**: The distinctive model worth deep investment. This product has two co-equal cores — **Catalog Core** (Library catalog truth: identity, sync, Path migration, trash→purge, membership) and **Read Core** (Read session and Page image fidelity). Neither outranks the other. Map: [domain-distillation.md](docs/engineering/domain-distillation.md).
_Avoid_: calling Rust `core/`, Dart `app/lib/core/`, or the Catalog Shared Kernel “the Core Domain”.

**Supporting subdomain**: Product capability that enables Catalog or Read but is not itself the distinctive model (for example browse shell, Home assembly, facet dictionaries, history/stats, metadata backup or writeback analysis).
_Avoid_: elevating Supporting work above Core invariants.

**Generic subdomain**: Commodity capability with no product-distinctive rules (for example app settings host wiring, bootstrap routing, pure-Dart utilities under `app/lib/core/`, design-system UI kit). Prefer thin wraps over inventing domain language.
_Avoid_: growing product invariants inside Generic packages; calling Generic packages Core Domain because the path contains `core`.

**Distillation**: Separating Core Domain from Supporting and Generic subdomains so investment and review follow product distinctiveness. Distillation tier is not module ownership or Shared Kernel membership. Guide: [domain-distillation.md](docs/engineering/domain-distillation.md).
_Avoid_: using Distillation as a reason to mass-move packages; conflating Distillation with Clean Architecture layers.

**Feature public API**: Exported contracts, observable state and UI capabilities consumed by other modules, with concrete dependencies bound by the host. ADR-0034/0051.
_Avoid_: cross-feature deep imports, shared code importing feature public APIs.

## Libraries and resources

**Library**: A user's collection associated with one Library root. A Comic library holds imported Comics and Folder series; an Image set library holds Image sets. Each Library has its own display name and sync configuration. Multiple Libraries coexist, with global status on Home and browsing scoped to a Library.
_Avoid_: bookshelf as a domain term, merged Library, global catalog browsing.

**Catalog kind**: Whether a Library's catalog is a Comic library or an Image set library. Chosen at creation, orthogonal to local/remote access, and immutable afterwards.
_Avoid_: overloading `libraries.kind` local/remote to mean Comic vs Image set.

**Comic library**: A catalog kind whose catalog is Comics and Folder series. May be Local or Remote.
_Avoid_: calling every Library a Comic library when Image set libraries exist.

**Image set library**: A catalog kind whose catalog is Image sets rather than Comics or Folder series. Local-only in the current product; sync settings (manual, on startup, or interval) belong to the Library like other Local libraries.
_Avoid_: album library, treating Image sets as Comics or Series, WebDAV Image set library.

**Image set**: A physical collection boundary in an Image set library: every first-level subdirectory of the Library root (including empty trees). Only loose images directly under that subdirectory are catalogued as Image set images. Nested files and Library-root loose images or image archives are not Image sets. Browse and Read order are Artwork order × in-Artwork page order. Catalog cards and detail headers use a persisted cover JPEG (long edge ≤512) derived from the set’s default first visible page; Artwork tiles and Artwork page grids use a persisted preview JPEG per Image set image (long edge ≤512); Read still uses page bytes. ADR-0071/0079/0067/0080.
_Avoid_: album, Series, Comic, Library root image set, root-archive Image set, virtual Image set as a second catalog kind, treating nested archives as Image sets or as carriers of Image set images, treating page-bytes as the catalog cover or detail-grid preview cache.

**Image set image**: One catalogued loose image file directly under an Image set directory (set root). Byte-identical copies at different locations are distinct Image set images until a later content-identity decision says otherwise. Every Image set image belongs to exactly one Artwork. Detail-grid previews persist a per-image JPEG thumbnail (long edge ≤512) keyed by `image_set_image_id`; Read loads page bytes. ADR-0080.
_Avoid_: Set image as content-hash identity, Comic page as the Image set catalog entity, cataloguing nested-directory images, archive members, or Library-root loose images as Image set images, treating page-bytes as the detail-grid preview.

**Artwork**: The catalog-only manage-and-browse unit inside one Image set (Chinese UI: **作品**). Holds ordered pages (Image set images), optional title and external links, and Tag/Parody/Character facets. Replaces Image set submission. Created by auto-catalog or from selected pages; empty create is forbidden. Never renames disk files. ADR-0079.
_Avoid_: Image set submission, 投稿 as an English domain term, second Image set, cross–Image set playlist, Artwork Author.

**Unclassified resource**: A persisted, library-scoped observation of a loose image or an image archive file (zip/rar/7z and cbz/cbr/cb7) that Image set sync registers but does not catalogue as an Image set or Image set image. Archives are whole-file rows; members are not expanded at sync. Epub and PDF are ignored. Paths under an Image set directory may record that set’s id without becoming catalog membership. Public list/summary APIs and Home/Media inventory composition are available; management UI is deferred. Unclassified has no Content rating. ADR-0071.
_Avoid_: Library root image set, pending resource as Comic probe vocabulary, treating Unclassified as a second catalog kind.

**Image set archive ingest**: Explicit user action that extracts image members from an Unclassified image archive into a target Image set directory root (keep basenames), then auto-catalogs new files as Artworks. Session lifecycle `in_progress` → complete → optional source retire; reopen while the archive remains. Sync must not expand archives. Requires Image set resource mutation; blocked while the target Image set is trashed. ADR-0079.
_Avoid_: sync auto-expand, virtual in-archive Artwork, automatic source deletion.

**Image set image dimensions**: The pixel width and height of one Image set image as catalog facts observed at sync or copy-in. They may be absent when probing fails or for rows catalogued before dimensions were stored. They are not a Reader decode cache.
_Avoid_: layout page height, thumbnail size, Resource file size, Dart-only aspect peek as the catalog source of truth.

**Image set workspace** (historical): Former logical management projection (user order, exclude/include, submissions) under ADR-0064. Withdrawn as a product concept by ADR-0079 in favour of Artwork order and trash → purge.
_Avoid_: treating workspace as a current domain term, Workspace row/ID, virtual Image set.

**Image set image exclude** (historical): Former hide-from-default-view flag under ADR-0064. Withdrawn by ADR-0079; visibility is Artwork / page trash only. No legacy exclude migration.
_Avoid_: exclude as a current product concept, soft delete as disk deletion.

**Image set trash**: Hide an entire Image set (directory set) from browse, search, cover targets, resource-analysis targets and Read while retaining catalog rows (including Artworks and their trash state), metadata, and the on-disk folder for restore. Distinct from Artwork trash and Artwork page trash. Sync that still observes the folder does not clear trash. While trashed, archive ingest is forbidden. ADR-0072/0079.
_Avoid_: operating-system recycle bin, conflating set trash with Artwork / page trash.

**Image set restore**: Restore browse/search/read visibility of a trashed Image set together with its retained Artworks, metadata and facet junctions. Artwork / page trash state is unchanged. ADR-0072/0079.
_Avoid_: restoring deleted files, clearing Artwork trash as a side effect of set restore.

**Image set purge**: Explicit permanent removal of an already-trashed Image set. Local purge validates paths, deletes the set directory on disk, then clears catalog rows; missing directories count as success; disk deletion failure leaves the set trashed. Remote purge removes records only. Never automatic. ADR-0072.
_Avoid_: automatic cleanup, conflating purge with Artwork page purge or mutation-off silent disk delete.

**Artwork trash**: Hide an Artwork from default listings and Read construction while retaining its row, facets, links and pages for restore. Distinct from Image set trash and from Artwork page trash. ADR-0079.
_Avoid_: Image set image exclude, auto-trashing an Artwork merely because all pages are page-trashed.

**Artwork page trash**: Hide one page (Image set image) from default Artwork visibility and Read while retaining the catalog row for restore. When every page is page-trashed, the Artwork is hidden from default listings without auto Artwork-trash. ADR-0079.
_Avoid_: exclude, soft delete as disk deletion.

**Artwork restore**: Clear Artwork trash or Artwork page trash and restore default visibility. ADR-0079.
_Avoid_: restoring purged disk files.

**Artwork purge**: Explicit permanent removal of an already-trashed Artwork or page. Deletes disk files only when Image set resource mutation allows; purging the last page removes the Artwork; purging an Artwork purges its pages. Never automatic. ADR-0079.
_Avoid_: automatic cleanup, purge without prior trash, mutation-off silent disk delete.

**Image set submission** (historical): Former optional ordered membership subset inside one Image set (ADR-0064). Replaced by Artwork (ADR-0079).
_Avoid_: submission as a current domain term, 投稿 as English.

**Comic user collection**: Catalog-only ordered membership of Comics inside one Library. Not a Catalog kind, Folder series, or disk folder. Membership follows `comic_id` (Path migration rekeys; unverified sync delete+insert drops the old id). ADR-0076.
_Avoid_: 投稿 as an English domain term, second Image set, cross–Image set playlist, treating collections as Artworks.

**Image set resource mutation**: Per Local Image set library opt-in (default off) that allows the app to copy image files into an Image set directory root or delete Image set image files on disk (including Artwork purge and archive ingest extract). When off, operations that require disk write fail the gate. Distinct from Resource metadata embedding. ADR-0064/0071/0079.
_Avoid_: global app_settings-only gate, Comic writeback as the Image set file gate, mutating archives in place, managed layout takeover, reinterpretation as exclude/include.

**Image set metadata**: An Image set's user-facing name and Author facet bindings, plus Tag / Parody / Character as a write-through aggregate cache of non–Artwork-trashed Artworks, together with Metadata field locks where a sync scan source exists. The name's scan source is the first-level folder basename; facet dictionaries are the shared global Author and Named metadata facet tables. Set T/P/C user writes are read-only; Author remains manually set-scoped. ADR-0079.
_Avoid_: Comic metadata pipeline for Image sets, Library display name as the Image set name, archive basename as Image set name scan source, dual-editing set T/P/C beside Artworks.

**Image set facet rollup**: Write-through persistence of `image_set_{tags,parodies,characters}` as the union of Tag/Parody/Character bindings on Artworks that are not Artwork-trashed, refreshed in the same transaction as Artwork facet writes. Dictionary attachment_count counts Artwork bindings per work. ADR-0079.
_Avoid_: async eventual rollup as the source of truth, counting only set-cache rows for attachment_count.

**Image set sync**: Reconciliation of an Image set library with its Library root (manual, startup, or scheduled): discover Image sets, Image set images, and Unclassified resources, then remove catalog or Unclassified records only where a complete observation confirms absence. An inaccessible root, cancelled sync or failed write preserves all records. A directory tree that cannot be fully listed preserves its prior Image set images and Unclassified rows under that tree and may warn without counting as deletion evidence. Successful commits are library-scoped and atomic. Newly discovered Image set images are auto-catalogued into Artworks (strategy A). Sync does not expand archives and does not clear Artwork / page trash. ADR-0071/0079.
_Avoid_: listing archive members to catalogue Image set images, treating an unreadable root as an empty library, inventing a Library root image set, regrouping images already in an Artwork.

**Image set catalog query**: The Image set library's own filter/sort/group page query. Sorts by display name, image count, catalog insertion time (when sync first catalogued the set) or relative path; filters by Author / Tag / Parody / Character (any bound name, or unassigned); Author grouping repeats a multi-author set once per matching Author group, with unassigned sets last. Its default order (display name, natural) is the Image set catalog order among Image sets. Inside a set, default browse order is Artwork order (natural by title else id) with pages in page order.
_Avoid_: assembling Image set browse through Comic/Series browse facades, progress/rating/content-hash query dimensions for Image sets, carrier-shape filters for root-archive sets.

**Home page**: Default `/home` route with Home page counts, Reading activity stats, Library management and dismissible Home library alerts. Continue reading uses Reading history; the former continue-reading Top N and Recently added blocks are retired by the ADR-0020 implementation revision. Presentation belongs to home; counts/activity belong to reading_stats. It has no permanent global sync action. ADR-0020.
_Avoid_: current-Library dashboard, Home scan, Home dashboard.

**Home page counts**: Cross-Library catalog counts for Comics, Series and global Author/Parody/Character/Tag dictionaries, reflecting visibility after Comic trash. Distinct from reading behavior metrics; owned by reading_stats.
_Avoid_: read count, Reading activity stats.

**Home library alert**: Dismissible status for a particular Library: unreachable root, failed/stale sync or resources detected by a probe. An alert may offer sync for that Library.
_Avoid_: permanent Home scan button, notification center.

**Library resource probe**: Read-only root enumeration compared with the last successful Library resource snapshot to count added/changed/removed Resources. It does not parse archives, write catalog entities or acquire the library write lock. Sync follows user confirmation. ADR-0021.
_Avoid_: automatic sync, file watcher, lightweight scan.

**Library resource snapshot**: Persisted normalized location key, modified time, size and resource type from the end of the last successful sync. Failed/cancelled sync does not replace it; it is neither a backup nor Comic identity.
_Avoid_: scan cache, content hash index.

**Recently added on Home** (historical): Retired cross-Library list of recently imported Comics. The ADR-0020 implementation revision removed this Home block and its Dart data interface; it is not part of the current Home page.
_Avoid_: recommendations, discovery feed, For you.

**Local library**: A Library rooted in a local directory; imported Resources can be read offline.
_Avoid_: local bookshelf, disk collection as a separate domain type.

**Remote library**: A Library rooted in WebDAV, discovered and read through streaming Resource access without caching a whole Comic to disk.
_Avoid_: official cloud account, online bookshelf.

**Library root**: A Library's unique local directory or WebDAV root URL; discovery and reconciliation are relative to it.
_Avoid_: Saved path in new designs, mount point.

**Saved path**: Retired name for a Local library root. The old Path UI/API is removed; only legacy schema/migrations retain the name. Library creation uses Library form through Home or the shell flyout. ADR-0014.
_Avoid_: Selected Paths page, extending Saved path to remote URIs.

**Comic**: An independently readable work in a Library, corresponding to one Resource. Its ID derives from the normalized resource location. Dart Comic is an owner projection entity with invariants, draft application and metadata diffs; Rust owns transactional writes. ADR-0041.
_Avoid_: item/work as an ambiguous replacement, Dart transaction aggregate.

**Comic identity**: Identity anchored to a normalized local path or WebDAV resource URL, not content hashes. Moving/renaming changes `comicId`; Path migration preserves continuity when eligible. ADR-0001/0013.
_Avoid_: content ID, file fingerprint identity.

**Path migration**: Rekeying an existing Comic/Series/Image set after a verified location change while preserving its user state; explicit readable Local root changes retain eligible relative-path continuity (including Image set Metadata field locks and facet bindings). Unique matches of previously recorded full-content fingerprints also permit automatic continuity for Comic/Series and **Image set directory sets** (root-loose digest; ADR-0074); weak fingerprints and ambiguous copies do not, and records without prior content evidence cannot be matched retroactively. Ambiguous duplicate-digest removed∩added groups in **Comic** libraries require an explicit **path migration candidate** confirmation (`confirmed` / `rejected`) before rekey (ADR-0073). Image set ambiguous digest groups stay ordinary delete plus insert with no confirmation gate.
_Avoid_: content-hash identity, unconditional rename preservation, Metadata refresh.

**Comic deletion**: Historical umbrella for the user-driven trash-then-purge lifecycle. Use the specific stage in new text. Sync orphan cleanup and Library removal delete records, not Resources. ADR-0012/0023.
_Avoid_: automatic disk deletion, removal implying local files are always retained.

**Comic trash**: Hide a Comic from all browse/search/Series/history surfaces and prevent reading while retaining records, metadata, locks, history and Resource for restore. Local/Remote behavior is the same. Sync never resurrects it; a vanished Resource may still be orphan-cleaned. ADR-0023.
_Avoid_: operating-system recycle bin, archive, simple visibility toggle.

**Comic restore**: Restore visibility/readability of a trashed Comic together with its retained metadata/history. ADR-0023.
_Avoid_: restoring a deleted file.

**Comic purge**: Explicit permanent removal of an already-trashed Comic. Local purge validates paths and deletes its Resource before clearing records; missing Resources count as success, disk deletion failure leaves records trashed. Remote purge removes records only. It is never automatic. ADR-0012/0023.
_Avoid_: automatic cleanup, system recycle-bin emptying.

**Resource**: Original local file/directory or WebDAV file that may be discovered and imported as a Comic. Parsing before import is independent of Comic identity/user metadata; sync, refresh, reading and thumbnails share Resource access rules.
_Avoid_: file when directory/remote support matters, asset.

**Resource fingerprint**: Versioned SHA-256 evidence captured from a Resource together with its observed type, size and modification time. File fingerprints cover all bytes; image-directory fingerprints cover image bytes in reading order, and neither establishes Comic identity.
_Avoid_: content ID, current-content proof without a fresh read.

**Quick Resource check**: A comparison of current Resource observations with the saved fingerprint's observations without reading content. No detected change is weaker than content equality; directory observations and unknown modification times may be inconclusive.
_Avoid_: integrity verification, unchanged-content guarantee.

**Strict Resource verification**: A fresh full-content fingerprint comparison against saved evidence, bypassing the observation cache. Verification reports content equality, change or unavailable evidence without replacing the saved baseline; errors remain errors.
_Avoid_: metadata refresh, Library sync, baseline renewal.

**Resource access**: Uniform listing, stat and read-only streaming of Resources under a Library root, implemented by filesystem or WebDAV adapters.
_Avoid_: UI-specific protocol branches, cloud SDK, VFS as the domain name.

**Comic resource information**: Facts describing a Comic's Resource: its location, format, byte size and page count. Distinct from descriptive metadata, catalog timestamps and reading activity.
_Avoid_: physical file information when directories or WebDAV Resources are included.

**Comic metadata**: Descriptive catalog information about a Comic, including its title, description, publication date, content rating and descriptive facets, together with their field locks. It may originate from Resource parsing or user edits; provenance does not make it Resource information.
_Avoid_: digital-world metadata, user-only metadata.

**In-app metadata**: The current Comic metadata held in the application catalog. It may include parsed values and later user edits, so it can differ from metadata currently stored in the original Resource until embedding succeeds.
_Avoid_: user-only metadata, treating a successful past embedding as proof that current Resource values still match.

**Original Resource metadata**: Comic descriptive metadata represented in a Local Resource. Metadata refresh reads supported values into the catalog; Resource metadata embedding writes catalog values back to the Resource. The two representations can differ between those operations.
_Avoid_: treating it as the Resource's location, format, size or page-count information.

**Scan**: Root traversal and Resource discovery/registration/parsing. User-triggered Scan and Library sync refer to the same operation; domain documentation prefers Library sync.
_Avoid_: import/index when reconciliation semantics matter.

**Library sync**: Reconcile a selected Library with its root: discover/add, merge unlocked metadata, perform eligible Path migration and remove remaining orphans. Unreachable remote roots preserve existing records. Removing a Library clears its Comic/Series records. Core invalidates affected reading sessions and shares the library write seam with Metadata refresh and local-root migration.
_Avoid_: refresh, generic synchronization without mirror/removal semantics.

**Library sync plan**: A Comic-library-only, read-oriented proposal of one prospective Library sync (adds, removes, eligible Path migrations, and ambiguous **path migration candidate** groups) built for user review before apply. It is not a Library resource probe, not an in-flight Library sync run, and is not persisted as app data; applying uses that plan artifact (or rejects it as stale). Image set libraries have no Library sync plan gate.
_Avoid_: sync preview as a synonym for probe, scan cache, treating the plan as already-committed catalog truth.

**Library sync run**: One user- or schedule-triggered Library sync job with a fixed **Library sync run scope**. Concurrent runs share a single-flight library write seam; a new run does not start while another is active. Cancel ends the whole run, including any remaining Libraries in an all-libraries scope.
_Avoid_: treating every Library row as independently in-flight during one run, parallel multi-Library sync as the default product model.

**Library sync run scope**: Which Libraries a Library sync run will process: a single Library, or every Library (sequential). Scope is not the same as which Library is actively syncing at a moment.
_Avoid_: null target as “every row is scanning”, sync-all as simultaneous busy on all Libraries.

**Active Library sync target**: The Library currently being reconciled inside a Library sync run. Row-level “syncing” applies only to this Library; other Libraries in the same all-libraries scope are waiting in that run, not syncing. Libraries outside the run scope stay idle while their sync actions stay unavailable until the run ends.
_Avoid_: global busy flag as per-Library sync status, painting every Library as scanning because a run is active.

**Supported resource formats**: Per-Library Resource format categories included in the next sync. Disabling a category excludes those Resources and makes corresponding catalog Comics orphans on that sync.
_Avoid_: browse media filter, global import-format setting.

**Resource format category**: Selection groups `folder` (`dir`), `pdf`, `epub`, `archive` (zip/cbz/rar/cbr/7z/cb7), expanded to resource types by core. Remote libraries do not initially import folders.
_Avoid_: raw extension list as the preference model.

**Scan on startup**: Per-Library switch for one incremental sync after application startup, independent of Scan interval.
_Avoid_: retired global autoScan preference, generic automatic scan.

**Scan interval**: Per-Library incremental sync schedule: disabled/hourly/every_6_hours/every_12_hours/daily/weekly. Its anchor is application startup or enabling/changing the interval; scheduling runs only while the application runs.
_Avoid_: cron, global scan interval.

**Pinned library**: Library listed before unpinned Libraries on Home and the shell flyout. New Libraries start pinned at the end of the pinned group. ADR-0009.
_Avoid_: favorite Library, sticky-header semantics.

**Unpinned library**: Library with `pinned = false`, following the pinned group. Drag reorder may move it between groups; it is not hidden/collapsed.
_Avoid_: secondary Library, hidden Library.

**Library sidebar order**: User order within each pinned/unpinned group. Library listing returns pinned first, then group order; unrelated to Series member order/locks.
_Avoid_: Series sortOrder, unspecified Library sorting.

**Library reorder mode**: Retired sidebar-wide mode. Home now supports long-press drag reorder without a separate mode; the exit command remains for exclusion with browse selection/sorting state.
_Avoid_: current sorting page, standalone pin toggle.

## Organization and metadata

**Series**: Named ordered Comic collection within one Library, maintained from immediate parent folders by sync. A Comic belongs to at most one Series; after successful rebuild, every resolvable parent yields a Folder series, including the Library root. Members use natural filename order unless a manually saved floating-point order is locked; unlocking restores filename order on the next sync. Status/planned volumes have metadata locks. Rust owns membership/order writes.
_Avoid_: album, cross-Library collection.

**Folder series**: Series derived from a Comic's immediate parent directory, including root-level Comics. Identity derives from normalized local/remote `folder_path` within its Library.
_Avoid_: title inference, automatic title grouping.

**Series folder information**: The folder location anchoring a Folder series. It does not describe a readable Comic Resource or the Series membership and order.
_Avoid_: Series file, Series Resource.

**Series metadata**: A Series' descriptive name, serialization status and planned volume count, together with their field locks. Membership and member order are separate facts. Only the name has a Library scan source (folder basename); status and planned volumes are user editorial and are never filled from sidecar or member ComicInfo (ADR-0078). Planned independent Series descriptions, credits, tags, publication dates, title variants and covers belong to the Series. Applying selected values to members requires an explicit choice (ADR-0093).
_Avoid_: Series contents, actual volume count as a synonym for planned volume count, Series sidecar as a Comic Metadata Provider envelope.

**Library root series**: Folder series whose folder path equals its Library root.
_Avoid_: pinned Series, separate isRoot entity.

**Prefer library root series**: Default-enabled browse preference exposed in Settings: place the root Series first if it survives filtering; retain current ordering/grouping for the rest.
_Avoid_: pin Series, a Series grouping mode.

**Group by serialization status**: Flat Series ordering in status blocks: ongoing, completed, hiatus, cancelled, unknown, with the current sort inside each block. Independent of filtering/sorting; default grouping is none.
_Avoid_: serialization filter, collapsible headings.

**Group by series**: Default flat Comics grouping: root-Series members first, other Folder series by ascending name, unassigned Comics last; preserve current Comic sort within blocks. No headers/collapse, and independent of Prefer library root series.
_Avoid_: expand by Series, Series mode list.

**Default library display target**: Application preference selecting Comics (default) or Series on entering Library browsing, distinct from a temporary tab change.
_Avoid_: homepage tab, default interface.

**App preference**: Preferences persisted by Dart SharedPreferences. They can apply across the app or be keyed by Library ID. Generic `app_settings` owns appearance/update schema and ReadingPreferences ACL primitives; Reader owns reading enums/semantics (ADR-0016/0046). Browse shell prefs live under `library_browse`; Smart facet match under `comic`; Home probe hints under `home` (ADR-0081/0082; Healthy mode removed by ADR-0086). Do not re-absorb owner toggles into `AppSetting`.
_Avoid_: Library property, settings.json, AppSetting DTO as a domain term.

**Library browse preference**: App preference keyed by Library ID for Comics, Series and Image set catalog filters, grouping, sorting and page size (ADR-0089). Comics author filters store stable IDs and tag filters store names. Comics language, parody and character selections stay in memory per Library until process exit. Prefer library root series and Default library display target remain shared shell preferences (ADR-0081).
_Avoid_: per-Library database settings, Library property.

**Library property**: Configuration attached to one Library and persisted through FRB/Rust SQLite: root/display name, startup/interval sync, formats, pinning and sidebar order.
_Avoid_: application preference, Library settings form.

**Settings list–detail**: Responsive Settings navigation: wide screens show a primary settings list and selected category detail, defaulting to the first item; narrow screens navigate from a full-width list into detail. The app sidebar is hidden. Back exits Settings on wide screens and returns to the list from narrow detail.
_Avoid_: app navigation rail, nested global sidebar.

**Tag**: Global named descriptive metadata attached to Comics and usable for filtering. Independent of Author, Parody, Character and Language.
_Avoid_: all metadata facets collectively called Tags.

**Tag contribution**: A source entry's support for a Tag association on one Comic or Series. Multiple entries can support the same association. Withdrawing one contribution preserves other sources' support and manual or unattributed associations. Removing an association leaves the global Tag intact. ADR-0093.

**Tag dictionary import**: Idempotent import of a JSON name array or `{ "tags": [...] }` into the global dictionary: trim/discard empty names, skip exact-name matches, preserve existing Tags and do not attach Comics. ADR-0011.
_Avoid_: EhTagTranslation integration, Comic metadata import.

**Author**: Credited entity with a stable ID, mutable unique case-sensitive display name and optional links/details. Artists, circles and original creators share this type; legacy name-only data becomes an unverified Author. ADR-0024.
_Avoid_: name-only string identity, separate Circle entity, Author profile as the domain name.

**Verified author**: Author with at least one Creative platform link. Indicates in-app information completeness, not external official verification.
_Avoid_: verified platform account, official badge.

**Creative platform**: Closed priority order Pixiv, X, Patreon, FANBOX, Discord used only for Verified author. Other links are excluded from verification. ADR-0024; image role removed by ADR-0069.
_Avoid_: any social platform, Other contributing to verification, Author alias, platform image resolution.

**Author link**: User-entered external URL, with platform inferred from its hostname. Multiple links are allowed; Creative platform links contribute to verification, Other links are navigation only. Known Creative hosts must match a profile URL shape to be accepted; other hosts need only a valid absolute http(s) URL. ADR-0024 / ADR-0069.
_Avoid_: OAuth binding, platform login, manually chosen platform, platform-scraped display names.

**Author image**: User-chosen avatar and background for an Author, stored as an app-generated persisted thumbnail plus a detail HD bitmap; each slot is independent and may be cleared. When unset, the slot is empty (placeholder), never a Comic cover and never a remotely fetched platform profile image. ADR-0069.
_Avoid_: Author profile, cover preview, Author thumbnail as a product synonym, platform profile image, Comic cover as Author image.

**Parody**: Original work/IP referenced by a Comic, allowing multiple values or a literal original-work value. Unrelated to Folder series.
_Avoid_: Series, legacy work kind.

**Character**: Character name attached to a Comic for display/filtering, separate from Tag and Author.
_Avoid_: character Tag, legacy actor kind.

**Named metadata facet**: The compatibility vocabulary for the built-in Tag, Parody and Character classifications. Author retains its independent identity and Language remains a closed list.

**ChipCatalog**: A global, non-nested metadata classification (Chinese UI: 分类) with stable identity and shared display and selection rules. Character, Parody and Tag are its built-in semantics.
_Avoid_: Resource Catalog, Flutter Chip, nested classification.

**MetadataChip**: A stable metadata label (Chinese UI: 标签) belonging to exactly one ChipCatalog. Equal names in different catalogs describe separate labels.
_Avoid_: Author, Language, Series, a name as a permanent identity.

**ChipAlias**: An alternative name (Chinese UI: 别名) belonging to one MetadataChip, without a separate label identity.
_Avoid_: duplicate label, cross-catalog identity.
_Avoid_: metadata field when facet identity matters, tag family.

**Named facet attachment count**: Number of currently visible Comics attached to a facet across Libraries (by stable identity for Author), including zero for unused entries; used in candidate ordering and metadata chips.
_Avoid_: session reference count, popularity, ref_count.

**Pinyin-assisted name match**: Client-side name filtering: Latin input matches case-insensitive substrings or toneless full/initial pinyin; Han input uses display-name substrings only. Applies to facet selection and Author/Tag management search, not exact facet-token catalog search.
_Avoid_: fuzzy/full-text search engine, pinyin catalog index.

**Smart facet match**: Default-enabled application preference improving metadata-form candidate order, never auto-selecting or inventing names. Author signals use whole dictionary names as case-insensitive substrings in title, filename without extension and relative parent path segments; independent matching sources raise rank, identical title/filename count once, and brackets are not specially parsed. Other name facets use attachments of sibling Comics in the same non-root Folder series. Signal matches precede attachment count and show their source; the toggle lives in Settings only.
_Avoid_: automatic tagging, suggested values written without selection.

**Comic catalog query**: Shared Library/search query: Dart assembles filter intent; core owns SQL predicates and typed facet helpers. Browse keyword uses FTS5 search documents (ADR-0068), not title-only `LIKE`.

**Search document**: Per-Comic / per-Series SQLite row feeding an FTS5 trigram index (title/name, authors, tags, characters, parodies, description or folder text). Maintained on Library sync and metadata writes; browse keyword MATCH filters candidates before facet AND and user sort (ADR-0068).
_Avoid_: duplicate Flutter WHERE implementation, in-memory matches.

**Language**: A single Comic text-language value, canonically Chinese, Japanese, English, Korean, Spanish or Other; absence means unknown. Localize known names for display and preserve unrecognized imported values; unrelated to interface locale. ADR-0057.
_Avoid_: UI language, translation language, free-form Tag.

**Content rating**: User-set unknown/safe/r18 Comic classification. Path-based automatic detection is retired. Explicit Tab age-restriction filters may hide Comics by rating without changing the stored value.
_Avoid_: automatic r18 path marking, age filter as stored rating, reintroducing a global Healthy mode.

**Comic metadata form**: Validated/normalized editable draft for title, summary, release date, rating and facets/languages. Save only values changed from the opening snapshot and automatically lock those fields; unchanged drafts do not write. Locks may also be toggled without value changes; report validation per field.
_Avoid_: metadata DTO, generic Comic form.

**Comic aggregate write set**: Comic row, metadata/field locks and facet junctions committed in one Rust transaction. Core owns partial updates, merging and atomicity; Dart only projects values and computes draft diffs. ADR-0002/0026/0041.
_Avoid_: ComicAggregate class in Dart, frontend transaction.

**Publication date recognition**: User-initiated identification of a Comic's first-publication date from its trailing Page images. It produces a report, including conflicts with existing dates, for confirmation before metadata changes; users may opt out of confirmation.
_Avoid_: Library sync, Metadata refresh, online metadata scraping, recognizing printing or translation dates as publication dates.

**Publication date candidate**: A proposed first-publication date together with the Page and text that support it. A candidate is evidence for review, not an already committed Comic metadata value; incomplete dates do not imply missing calendar components.
_Avoid_: recognized date as guaranteed truth, fabricated month or day.

**Publication date recognition report**: The results of Publication date recognition for selected Comics or a Comic library, including proposed dates, supporting evidence, conflicts and unresolved outcomes. Generating a report does not itself change Comic metadata.
_Avoid_: Metadata backup, treating a candidate as an applied change.

**Needs metadata**: No user metadata other than title: no facet attachments, languages, summary or release date, and rating unknown. Derived from current values regardless of provenance or field locks, not editing history. Resource status and storage analysis exposes a read-only work queue of matching Comics (Comic trash exclusion; rating must stay unknown); the queue does not auto-write metadata.
_Avoid_: untagged, unedited, unstaged.

**Catalog selection mode**: Temporary cross-page Comics-tab multi-selection supplying IDs for bulk patch; excludes Library/Series reorder modes. Clears on Library/filter/sort/route changes and is absent from search.

**Series reorder mode**: Transient series-detail UI for long-press drag reorder of comics **within the current page** only; mutually exclusive with catalog selection. Drop persists via full-series `setSeriesItemsOrder` after splicing the page slice (ADR-0006).
_Avoid_: bulk patch itself, generic batch mode.

**Comic metadata bulk patch**: Sparse update of selected fields for Comics in one Library. Multi-value fields add/remove/replace; scalars replace/clear. Core merges per Comic and locks written fields; existing locks do not block user writes. Enter from Library selection or Series member shortcuts. ADR-0022.
_Avoid_: batch refresh, single-Comic form, Library sync.

**Series metadata form**: Validated draft for name/status/planned volumes. Planned volumes retain raw text (empty clears, positive integer sets). Save changed values only and auto-lock them; locks can change independently; validation is per field.
_Avoid_: SeriesForm DTO, Series metadata entity.

**Library form**: Validated creation/edit draft for required display name, local/WebDAV root, remote credentials (blank edit password preserves it), allow-HTTP and sync/formats settings. Local roots cannot equal/nest each other. Changing a readable local root preserves libraryId and migrates relative Comic/Series paths; an unreadable root is saved without immediate migration. No automatic sync or unchanged-draft write; all creation uses this form. ADR-0014.
_Avoid_: bare directory selection as creation, Library settings form.

**Metadata field lock**: Per-field protection from sync/refresh overwrite. Unlocked values are replaced only by parsed nonempty values; absent scan values never clear data. User-changed saved fields auto-lock; independent lock/unlock does not trigger sync/refresh. Series member ordering follows the same policy. Core centralizes merging. ADR-0006/0007.
_Avoid_: read-only flag, freeze, lock preventing explicit user edits.

**Metadata refresh**: Reparse a Comic, Series members or Library through Resource access and merge under field locks. Update Comic physical metadata without rebuilding thumbnails; Series refresh may update an unlocked folder name but not status/planned volumes/member order. Skip/report individual failures and retain writes on cancellation. Unreachable remote roots preserve data. Core shares a global single-flight library write lock with sync, failing immediately when busy. UI shows busy/completion summary, not live progress. No orphan cleanup or membership rebuilding.
_Avoid_: UI catalog reload, Library sync, rescan.

**Resource metadata embedding**: Persisting in-app Comic metadata into its original Local Resource for use outside the application. Distinct from Metadata refresh, which reads Resource metadata into the catalog, and Metadata backup, which creates a separate restore snapshot.
_Avoid_: Metadata refresh, Library sync, metadata backup as synonyms for source modification.

**Metadata scraping**: An explicit lookup of descriptive metadata for a Comic or Series from a selected network source. A dry run computes proposed changes without committing them. Users can skip the preview per source while retaining matching and field protections. ADR-0093.
_Avoid_: Metadata refresh, Library sync.

**Metadata proposal**: A suggested edit expressed in local Comic or Series terms. The catalog decides whether the edit is valid for the target. An absent suggestion leaves the current value alone. Source-only facts may help a reader match an entry without becoming catalog metadata. ADR-0093.
_Avoid_: External record replica, MetadataSnapshot as a synonym for a proposal.

**Source binding**: A user-confirmed association between one Comic or Series and an external entry at one network source. Bindings for different sources coexist. Field provenance identifies where an applied value came from independently of the current binding. ADR-0093.
_Avoid_: Resource location, field provenance as a synonym for binding.

**Metadata Provider**: Anti-corruption port that supplies portable Comic metadata snapshots from embedded Resource adapters, sidecar files, or user-import envelopes. Sync/refresh overlay a valid sidecar on embedded scan values; malformed/unsupported envelopes fail closed without changing catalog locks. Merge uses Metadata field locks and nonempty scan-merge. No network scraper SPI. ADR-0075.
_Avoid_: EhTag/network scrape hooks, Metadata backup import (force-lock restore), treating unsupported writeback as success.

**Metadata sidecar**: Sibling file beside a non-directory Comic Resource that carries ComicInfo metadata for the Provider port (`{stem}.ComicInfo.xml`). Distinct from ComicInfo embedded inside an archive or directory root.
_Avoid_: Metadata backup snapshot, in-archive ComicInfo as “sidecar”.

**Media page**: User-facing overview route that composes resource-status/storage summaries, Resource metadata embedding status and settings entry, and a Comic trash summary with trash-page entry. It owns layout and navigation into other modules’ public surfaces, not writeback execution, Comic purge rules, or Library management. ADR-0070 (supersedes ADR-0058 Media page scope).
_Avoid_: global Library manager, metadata dictionary management, embedding executor ownership, Comic trash lifecycle ownership.

**Resource status and storage analysis**: Feature module behind the Media page (`resource_analysis`): owns Inventory, Probing, Storage Accounting and Reconciliation as a query-side read model, and assembles the Media page from those capabilities plus other features’ public APIs. The product label remains Media. ADR-0070.
_Avoid_: second catalog, Media as writeback/trash domain owner, exact disk-usage claims.

**Catalog entry count**: Visible catalog holdings in analysis scope: non-trash Comics for Comic libraries; Image sets (not Image set images) for Image set libraries. Unclassified resources are inventory rows but not catalog entries.
_Avoid_: single mixed “item count”, counting trash Comics, counting Image set images as entries, counting Unclassified as catalog entries.

**Resource count**: Distinct Resources in analysis scope, deduplicated by Resource identity.
_Avoid_: counting each catalog link as a separate Resource.

**File count**: Enumerable files under Resources without expanding archive internals.
_Avoid_: treating archive members as separate files for this count.

**Image page count**: Reading-unit scale: Comic pages or Image set images in analysis scope.
_Avoid_: equating with File count or Resource count.

**Resource total size**: Deduplicated sum of known observed Resource byte sizes in a stated scope; unknown sizes are excluded from the sum and surfaced separately. Not exact disk usage when hard links, sparse files or allocation blocks are unaccounted for.
_Avoid_: disk usage, allocated blocks, treating unknown size as zero.

**Media observation**: Cached Probing result for a Resource (accessibility class, observed size/mtime, last checked time), distinct from a Library resource snapshot written on Comic sync commit. Opening the Media page reads observations; an explicit check refreshes them. ADR-0070.
_Avoid_: treating sync success as a Media check, live scan on every Media open.

**Metadata backup**: JSON snapshot of Comic user metadata, locks and orphan dictionary entries (`.hlmeta.json` / `.hlmeta.json.gz`), manually or automatically exported for external storage/restoration.
_Avoid_: database backup, Resource snapshot.

**Metadata backup import**: Manual restore matching comic_id, then normalized_path, then library_id+relative_path. Matched entries overwrite metadata and force all field locks; missing/ambiguous entries are skipped. Enter through Settings.
_Avoid_: implicit restore, dry-run as user-facing terminology.

**Metadata backup import preview**: Read-only use of the same matching plan to report restore/missing/ambiguous counts and examples before confirmation. Writes nothing, including orphan dictionary entries.
_Avoid_: committing import, dry-run in user copy.

## Design and UI

**Module ownership**: Complete visual/interaction behavior belongs to the design system; product workflows, domain presentation and collaboration belong to feature owners/shared product UI. For domain contracts, the producer owns them unless importing it violates a forbidden edge, creates a public cycle or is required by shared code. Shared domain vocabulary, application signatures, UI contracts and provider tokens use their corresponding shared layers, with implementations bound in composition. ADR-0045/0051/0053.
_Avoid_: most consumers determine ownership, all Ports in shared, unspecified shared component.

**Design system**: The application's complete visual/interaction system: theme/tokens, layout/motion, keyboard/focus/accessibility, component state and complex inputs. Uses presentation data/callbacks rather than business queries/navigation. Application dependencies stay within `app/lib/design-system/`; sole public entry is `design_system.dart`. ADR-0053.
_Avoid_: style collection only, every shared UI element, M3E wrapper layer only, root documentation archive.

**MD3E design system**: Material 3 Expressive direction of the production UI, assembled through the single buildAppTheme source. Design-system components use M3E color roles and the violet brand seed; product adapters remain with shared UI/features.
_Avoid_: parallel Baseline theme, new skin without naming the system.

**Tone-based color system**: Seed-derived color-role system based on HCT perceptual tone and role tone differences, not a fixed hex palette.
_Avoid_: toneBased surface-pair API, HCT color space alone.

**Dynamic color**: Platform wallpaper/accent color used as the seed of tone-based theme assembly; enabling it disables manual palette selection.
_Avoid_: MCU dynamic scheme variant, Monet as the cross-platform domain name.

**Reader color extension**: Focused Reader theme extension whose immersive canvas remains dark even in light application themes; accent roles follow the current shell ColorScheme.
_Avoid_: HentaiColorScheme, making the reading canvas follow shell brightness.

**Baseline UI**: Historical Fluent-oriented UI/theme, replaced as the production shell by MD3E Cutover. Residual names/components do not imply two active production systems.
_Avoid_: current legacy shell, parallel production skin.

**MD3E preview page**: Whole-page mock-data/Widgetbook composition for visual acceptance, separate from a production route with a ViewModel.
_Avoid_: production feature view, route page.

**MD3E Lab**: Historical pre-Cutover development stage. The production `app/lib/md3e/` package is retired; previews remain under `app/widgetbook/`.
_Avoid_: current production Lab module, active dual UI tracks.

**MD3E Pilot**: Completed stage connecting one feature (initially Settings) to MD3E components/theme with real data/navigation; retained for historical ADRs/PRs.
_Avoid_: beta skin.

**MD3E Cutover**: Feature-by-feature replacement of Baseline UI with MD3E and consolidation to one theme. The main cutover is complete; remaining preview/historical names do not reopen dual tracks. ADR-0031.
_Avoid_: unspecified large refactor.

**MD3E pattern**: UI composition named for a product scenario, communicating through ordinary data/callbacks without importing domain or feature code.
_Avoid_: feature orchestration, Figma frame as implementation truth.

**ViewObject**: Aggregate immutable screen presentation data, named `*ViewObject`, consumed by route pages/display layouts. Not a transport DTO or a state/command ViewModel.
_Avoid_: Entry for a screen aggregate, View, Dto, ViewModel.

**Route page**: Production route-bound `*Page` Widget that consumes a ViewModel and assembles real data into presentation inputs.
_Avoid_: Md3ePage in new production code, View as the route class suffix, preview shell called Page.

**Display layout**: Presentation/preview `*Layout` Widget consuming ViewObject data to assemble visuals. Distinct from reading layout modes and the general layout layer. Menu fragments may retain `*Entry`; boundary payloads use `*Dto`.
_Avoid_: View as the display-shell suffix, Page without a production route.

## Reading

**Reader**: Product module `features/reader/`: page IO, viewport/chrome, settings, Series volume navigation and Read session orchestration. ADR-0038; names in [domain-naming.md](docs/engineering/domain-naming.md).
_Avoid_: read_session module, Reading module ambiguous with history/stats.

**Read session**: Lifecycle opened from a Read session source (Comic by comicId, or Image set by library/image-set identity and start index or Image set image identity, including API helpers that construct a single-Artwork or whole-set Artwork×page flatten), with options such as incognito. There are no standalone/Series session modes or seriesId input. Reading history and reading activity apply only to non-incognito Comic sessions; Image set / Artwork sessions do not persist progress. Comic exit returns to the Comic detail page; Image set exit pops the stacked reader route. Image set sessions may move to the previous/next non-empty Image set of the same library in Image set catalog order (no wrap) or to an existing set by id; each move opens a new Read session source. Remote Comic Resources stream without whole-book disk caching. Entity/orchestration belong to Reader. ADR-0005/0038/0061/0079.
_Avoid_: Standalone read, Series read, Comic read, Read session as the module name, treating Image set as a Comic.

**Read session capabilities**: Domain flags derived from the Read session source (and incognito) that enable shared Reader shell features versus Comic-only ones (progress/stats, Series navigation, cover actions, native archive session/prefetch, go_router exit). Presentation and application consume the flags; they do not branch on catalog kind. ADR-0061.
_Avoid_: isImageSet UI gates, `image_set:` string protocol as business logic.

**Series reading context**: Optional core-derived seriesId/name/ordered Comic IDs/current index for volume navigation. Not a session mode or progress record. Absent when no Series applies; Flutter formats member titles using the existing indexed Comic title convention.
_Avoid_: Series session, Series reading mode.

**Reading history**: Global per-Comic last-read time/page across Libraries, used when reopening. Switching volumes flushes the current Comic's progress and opens the target at page one. Incognito sessions neither read nor write history. Clearing history leaves activity statistics intact.
_Avoid_: Series progress, Reading activity stats.

**Manual reading status**: One optional user-selected Comic choice: want to read (想读), reading (在读), read (读过), on hold (搁置) or dropped (抛弃). Only an explicit user command sets or clears it. It persists independently of progress, history, duration statistics, source bindings, scans and Series operations. Unset is absence, not a sixth choice. ADR-0095.
_Avoid_: automatic completion, serialization status.

**Reading progress (history list)**: Current history page divided by catalog Comic page count; total pages are not a persisted history field.
_Avoid_: independent history page-count storage.

**Reading activity stats**: Lifetime and current-local-day Reading duration displayed on Home, independent of catalog counts, Reading history and Manual reading status. Statistics accepts dated timing increments without Comic identity or page information. ADR-0095.
_Avoid_: completed-book counts, inferred reading intent, per-Comic time ledger.

**Finished comic**: Retired automatic last-page completion statistic from #479. ADR-0095 discards its historical marks and runtime backfill; it is not converted into Manual reading status.
_Avoid_: current statistic, automatic mark as read.

**Reading duration**: Monotonic foreground time for ordinary non-incognito Comic sessions. An open qualifies after ten accumulated foreground seconds across pauses, including the first ten seconds and later short increments. Closing or switching ends qualification. Lifetime duration and the current local day's subtotal commit together; no daily history is retained. Clearing history and catalog cleanup do not reduce duration. ADR-0095.
_Avoid_: estimated reading time, attention measurement, combining separate short opens.

**Scroll layout**: Continuous vertical Reader layout.
_Avoid_: Webtoon as a work classification or ambiguous mode name.

**Paged layout**: Reader layout advancing through discrete pages rather than continuous scrolling.
_Avoid_: single-page-only mode.

**Page image fidelity**: Preserve source bitmap appearance in a Read session. Decode page images at source resolution (no viewport `cacheWidth` downdecode) and keep GPU sampling fixed at `FilterQuality.high`; do not change quality for scrolling/idle state, sharpen/beautify, or switch quality at rest. When a source page’s longest edge exceeds the documented max-edge decode cap, proportionally scale the decoded bitmap so its longest edge equals that cap; ordinary pages stay at source resolution. Catalog covers/thumbnails are outside this rule: they use pre-scaled JPEG (long edge ≤512) with `FilterQuality.medium` and no viewport `cacheWidth`. The max-edge exception is not a license to soft-decode normal pages or to reintroduce viewport downdecode. This rule overrides Reader performance-tuning advice. See ADR-0060 and ADR-0065.
_Avoid_: scroll quality reduction, idle quality boost, page-image viewport `cacheWidth` downdecode, enhanced/sharpened reading.

**Page image copy**: Copy a page bitmap from a Read session to the system clipboard, distinct from Comic covers/thumbnails or saving/exporting files.
_Avoid_: share image, export page, save image.

**Auto-scroll**: Continuous downward movement in Scroll layout from the current position to the bottom of the last image. Readers choose a pace in seconds per screen independently of Paged layout and start movement for the current Read session only.
_Avoid_: automatic page turn, Auto-play mode.

**Auto-play mode**: Persisted application preference for Paged layout end-spread behavior after a full interval: single Comic, Comic loop, Series play, Series loop (default: single Comic). The enabled switch is session-only. Series capability derives from Series reading context and does not create a new session model.
_Avoid_: single/Series session modes, Series read.
