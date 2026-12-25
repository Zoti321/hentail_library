# Architecture Decision Records

本目录存放 **架构决策记录（ADR）**：记录「为什么」做出某个技术或结构选择，供后续开发与 Agent 技能参考。

协作文档地图：`CONTRIBUTING.md`、`AGENTS.md`。操作步骤（Gate、`gh`）在 `docs/engineering/`；**能测的不写长文**。

## 何时写 ADR

满足以下三点时再新增 ADR：

1. 做出了有长期影响的架构或技术决策
2. 备选方案曾认真权衡过
3. 未来维护者可能质疑「为什么当初这样选」

日常功能改动、小重构、命名调整不需要 ADR。

## 文件命名

```
0001-<short-kebab-title>.md
0002-<short-kebab-title>.md
```

编号递增；标题用英文 kebab-case，便于引用（如「见 ADR-0001」）。

## 维护约定

### Status

- **Accepted**：现行决策；正文与索引表 Status 列一致。
- **Superseded by ADR-000N**：整篇被后继 ADR 取代时，Status 写清取代关系；索引表同步；正文 Decision 可保留历史语境，但须在 Decision 前或 Status 下用一两句指向现行 ADR。
- **部分被 ADR-000N 取代**：Status 写明被取代的**范围**（例如「用户删除立即删盘」被 0023 取代，删盘安全与 sync 语义仍有效）；正文勿再写已与后继 ADR 矛盾的绝对句。
- **Deprecated**：不再推荐但未写清单一后继 ADR 时慎用；优先改为 Superseded 或 Accepted + 实现修订。

### 实现修订 vs 新开 ADR

- 实现细节、桥接方式、临时指标与代码对齐**不改变**当初 Decision 的「为什么」时，用正文中的 **实现修订** 引用块（`> **实现修订（YYYY-MM-DD）**：…`），风格对齐 ADR-0003、ADR-0015、ADR-0006。
- 需要记录新的长期架构选择、或备选方案曾认真权衡时，才递增编号写新 ADR；勿用实现修订块替代新决策。

### Superseded 与索引

- 索引行的链接编号与状态类别由 [ADR 引用检查](../../scripts/check_agent_text_references.py)核验；作者维护精确取代范围及父子 ADR 的双向互链。
- 取代关系以 **编号更大的 ADR** 为现行语义来源；读旧 ADR 时先看 Status 与实现修订。

### 避免过期快照

- Consequences 与「已实现」列表写**稳定事实**（删了哪些模块、用户可见行为），勿写会随 FRB codegen 变化的 **sync/async 入口计数** 等瞬时数字。
- 物理路径、目录分层以 `app/test/gate/` 与 ADR-0027、**ADR-0033**、**ADR-0034** 为准；勿保留 Wayfinder 迁移前的 `ui/features` 用语或已删除的 `shared/application/ports/` 路径。

## 模板

```markdown
# ADR-0001: 标题

## Status

Accepted | Superseded by ADR-000N | Deprecated

## Context

当时面临的问题与约束。

## Decision

我们决定……

## Consequences

### Positive

- …

### Negative

- …
```

## 索引

| ADR | 标题 | 状态 |
| --- | ---- | ---- |
| [0001](./0001-comic-identity-via-path.md) | Comic 身份锚定资源位置键 | Accepted（修订：含 WebDAV URL） |
| [0002](./0002-rust-core-via-frb.md) | Rust 核心层经 FRB 接管数据与 I/O | Accepted |
| [0003](./0003-unified-dev-logging.md) | 统一开发期日志（Dart `logging` + Rust `tracing`） | Accepted |
| [0004](./0004-production-diagnostics.md) | 生产诊断与用户支持（日志导出） | Accepted |
| [0005](./0005-unified-read-session.md) | 统一 Read session（仅 comicId；废弃系列阅读进度） | Accepted |
| [0006](./0006-series-item-sort-order-lock.md) | Series item sort order lock（Komga 式手动排序） | Accepted |
| [0007](./0007-metadata-field-locks.md) | Comic / Series metadata field locks（Komga 式） | Accepted |
| [0008](./0008-multi-library-and-webdav.md) | 多 Library 与 WebDAV Remote library | Accepted |
| [0009](./0009-library-sidebar-pin-and-order.md) | Library pin 与 sidebar order 落在 libraries 表 | Accepted |
| [0010](./0010-windows-app-data-profile-isolation.md) | Windows 上按构建变体隔离 App data profile | Accepted |
| [0011](./0011-tag-dictionary-no-ehtag.md) | 移除 EhTagTranslation 接入，保留通用标签字典导入 | Accepted |
| [0012](./0012-comic-deletion-deletes-local-resource.md) | 用户 Comic deletion 删除 Local Resource；sync / 删库不删盘 | Accepted（部分被 0023 取代） |
| [0013](./0013-path-migration.md) | Path migration：弱指纹 + Local 库根相对路径 remapping | Accepted；Library sync 弱指纹资格由 ADR-0054 取代 |
| [0014](./0014-retire-saved-path-ui-and-api.md) | 退役 Saved path / Selected Paths UI 与 Path API | Accepted |
| [0015](./0015-ios-pdf-via-vendored-pdfium.md) | iOS PDF 经 vendored pdfium 一等支持（去除 stub） | Accepted |
| [0016](./0016-app-preferences-via-shared-preferences.md) | App preference 经 SharedPreferences 持久化（取代 settings.json） | Accepted |
| [0017](./0017-ui-mvvm-presentation-layer.md) | Flutter UI 层 MVVM（Riverpod）命名与 View/Repository 边界 | Accepted |
| [0018](./0018-test-seams-and-ci-tiers.md) | 测试三层缝（Rust 真值 / FRB 线缝 / Dart 薄边）与 CI tier 命名 | Accepted |
| [0019](./0019-application-data-wipe-and-uninstall-options.md) | 应用数据清除与卸载数据选项（已废止应用内 wipe / 卸载删数据） | Accepted |
| [0020](./0020-home-page-multi-library-entry.md) | 首页 reposition 为多库阅读入口 | Accepted；stale-sync prompt 由 ADR-0083 取代 |
| [0021](./0021-library-resource-probe.md) | Library resource probe：轻量发现未入库 Resource | Accepted；Home probe delivery 由 ADR-0083 细化 |
| [0022](./0022-comic-metadata-bulk-patch.md) | Comic metadata bulk patch（core 批量用户元数据写入） | Accepted |
| [0023](./0023-comic-trash-before-purge.md) | 用户删除改为 Comic trash → Comic purge 两段式 | Accepted |
| [0024](./0024-author-stable-identity.md) | Author 稳定身份与创作平台外链 | Accepted（形象 / alias / `platform_display_name` 被 0069 部分取代） |
| [0025](./0025-author-platform-image-sources.md) | Author 平台形象解析采用本地可信来源适配器 | Superseded by ADR-0069 |
| [0026](./0026-library-write-seam.md) | Library-level write seam（库级写的锁与事务边界） | Accepted |
| [0027](./0027-flutter-ui-shell-layout-component-layers.md) | Flutter UI Shell / Layout / Component 四层与 shared 依赖边界 | Accepted |
| [0028](./0028-design-system-theme-extensions.md) | 设计系统主骨架（ThemeExtension + theme_tailor + Widgetbook dev） | Accepted |
| [0029](./0029-design-system-documentation-charter.md) | design-system 目录章程（规划文档、Agent 规范、ui-ux-pro-max 输出） | Accepted |
| [0030](./0030-md3e-lab-freeze-design-system-docs.md) | MD3E Lab 阶段冻结 design-system 文档；Lab 以 Widgetbook + md3e 为准 | Accepted |
| [0031](./0031-md3e-production-cutover-by-feature.md) | MD3E 生产迁移按 feature Cutover，完成后收缩 Lab 目录 | Accepted |
| [0032](./0032-single-theme-source-after-md3e-cutover.md) | MD3E Cutover 后 `shared/ui/theme` 只保留一套主题 | Accepted |
| [0033](./0033-flutter-feature-application-layer.md) | Flutter feature Application 层（Wayfinder） | Accepted |
| [0034](./0034-feature-public-api-only-cross-imports.md) | Cross-feature 协作 — public API only | Accepted |
| [0035](./0035-catalog-shared-kernel.md) | Catalog Shared Kernel 保留于 `shared/domain`（Comic / Series 部分分别由 ADR-0041 / ADR-0042 取代） | Accepted |
| [0036](./0036-comic-series-wayfinder-modules.md) | Comic / Series Wayfinder 模块切分（#457；Series 边由 ADR-0042 收紧） | Accepted |
| [0037](./0037-tone-based-color-system-m3e-roles.md) | Tone-based color system 与 M3E roles 为主（#470） | Accepted |
| [0038](./0038-reader-module-rename.md) | Product module `read_session` 更名为 `reader` | Accepted |
| [0039](./0039-domain-events-for-cross-feature-notification.md) | 跨 feature 协作 — 命令走 Port，事实走领域事件 | Accepted |
| [0040](./0040-record-projections-for-cross-module-readonly.md) | 跨模块只读投影使用匿名 record | Accepted |
| [0041](./0041-comic-entity-ownership.md) | Comic 实体迁入漫画模块（Dart 投影型实体，#489） | Accepted |
| [0042](./0042-series-entity-ownership-and-cross-module-contracts.md) | Series 实体迁入系列模块与跨模块契约（ACL / Slot / data 映射，#490） | Accepted |
| [0043](./0043-navigation-routing-decoupling.md) | 导航与路由解耦（抽象导航契约 + 集中式路由表） | Accepted |
| [0044](./0044-shared-ui-ownership-and-design-system-lane.md) | shared/ui 模块所有权判据与 Design System 层（#495） | Accepted |
| [0045](./0045-port-and-read-model-ownership.md) | Port 与读模型按可达性归属（生产者拥有，#503） | Accepted |
| [0046](./0046-reading-preferences-acl-and-schema-partitioning.md) | 偏好 schema 与领域类型的 ACL 分层（#517） | Accepted |
| [0047](./0047-design-system-owns-presentation-scaffold.md) | Design System 承接纯外观页级 scaffold（修订 ADR-0044 §1 判据） | Accepted |
| [0048](./0048-comic-metadata-module-and-author-tag-ownership.md) | `comic_metadata` 模块（原 `named_metadata`）与 Author / Tag 归属（收缩 Catalog Shared Kernel，#533） | Accepted |
| [0049](./0049-remaining-model-and-port-cohesion.md) | 剩余 models / ports 按 owner 与可达性内聚 | Accepted |
| [0050](./0050-riverpod-module-communication-and-use-case-cohesion.md) | Riverpod 模块通信与具体应用用例内聚 | Accepted |
| [0051](./0051-clean-architecture-composition-and-infrastructure.md) | 整洁架构组合根、基础设施与内层依赖 | Accepted |
| [0052](./0052-pure-dart-core-and-platform-boundaries.md) | 纯 Dart core、共享协作与平台实现边界 | Accepted |
| [0053](./0053-design-system-portable-interaction-boundary.md) | 完整视觉与交互设计系统、产品适配与可独立成包的依赖边界（修订 ADR-0044/0047/0052） | Accepted |
| [0054](./0054-verified-path-migration.md) | Verified continuity for automatic Path migration | Accepted; supersedes ADR-0013 weak-fingerprint sync eligibility |
| [0055](./0055-content-verified-path-migration.md) | Content-verified Path migration | Accepted; extends ADR-0054 |
| [0056](./0056-localized-date-picker.md) | Localized application-owned date picker | Accepted; supersedes ADR-0053 calendar locale restriction |
| [0057](./0057-automatic-local-metadata-writeback.md) | Automatic Resource metadata embedding | Accepted; supersedes ADR-0007 Language cardinality and affected scan-source assumptions |
| [0058](./0058-media-metadata-dashboard.md) | Media metadata dashboard | Accepted (historical); Media page composition superseded by ADR-0070 |
| [0059](./0059-single-nightly-dart-test-run.md) | Single nightly Dart test run | Accepted; supersedes ADR-0018 separate nightly UI job |
| [0060](./0060-page-image-fidelity-source-resolution.md) | Page image fidelity at source resolution | Accepted; decode-size-cap bullet partially superseded by ADR-0065 |
| [0061](./0061-read-session-capabilities.md) | Multi-source Read session and Capabilities | Accepted; partially supersedes ADR-0005 comicId-only entry wording |
| [0062](./0062-image-set-discovery-boundary.md) | Image set discovery boundary | Superseded by ADR-0071 |
| [0063](./0063-md3-standard-scheme-variant-and-contrast.md) | MD3 standard scheme variant and contrast | Accepted; partially supersedes ADR-0037 Decision §2 |
| [0064](./0064-image-set-workspace-and-resource-mutation.md) | Image set workspace and resource mutation | Accepted; managed-layout / root-archive clauses superseded by ADR-0071; workspace / exclude / submission superseded by ADR-0079 |
| [0065](./0065-page-image-max-edge-decode-safety.md) | Page image max-edge decode safety | Accepted; supersedes ADR-0060 decode-size-cap bullet |
| [0066](./0066-image-set-image-dimensions.md) | Image set image dimensions in catalog | Accepted |
| [0067](./0067-image-set-catalog-cover.md) | Image set catalog cover persistence | Accepted |
| [0068](./0068-catalog-fts5-search-documents.md) | Catalog FTS5 search documents | Accepted |
| [0069](./0069-author-image-user-upload.md) | Author image is user-uploaded, not platform-fetched | Accepted; supersedes ADR-0025 |
| [0070](./0070-media-resource-status-and-storage-analysis.md) | Media page composition and Resource status and storage analysis | Accepted; supersedes ADR-0058 Media page scope |
| [0071](./0071-image-set-conformance-and-unclassified.md) | Image set conformance layout and Unclassified resources | Accepted; supersedes ADR-0062 |
| [0072](./0072-image-set-trash-before-purge.md) | Image set trash → purge (directory set granularity) | Accepted; Artwork / page trash and no-exclude model in ADR-0079 |
| [0073](./0073-ambiguous-path-migration-confirmation-gate.md) | Ambiguous content-digest path migration confirmation gate | Accepted; extends ADR-0055 |
| [0074](./0074-image-set-content-verified-path-migration.md) | Image set content-verified Path migration (directory sets) | Accepted; extends ADR-0055 |
| [0075](./0075-metadata-provider-port.md) | Metadata Provider port (embedded / sidecar / user import) | Accepted; extends ADR-0007/0057 read paths |
| [0076](./0076-comic-user-collections.md) | Comic user collections (catalog-only) | Accepted |
| [0077](./0077-named-facet-rename-merge-and-remote-root-remapping.md) | Named facet rename/merge and Remote root remapping | Accepted |
| [0078](./0078-series-scan-sources-remain-name-only.md) | Series scan sources remain name-only | Accepted; clarifies ADR-0007 Series scan-source contract |
| [0079](./0079-image-set-artwork-and-archive-ingest.md) | Image set Artwork catalog and archive ingest | Accepted; supersedes ADR-0064 workspace / exclude / submission; extends ADR-0072 |
| [0080](./0080-image-set-image-preview-thumbnail.md) | Image set image preview thumbnail | Accepted; extends ADR-0067; Read fidelity unchanged (ADR-0060/0065) |
| [0081](./0081-library-browse-shell-preferences-ownership.md) | Library browse shell preferences ownership (`preferLibraryRootSeries` / default display target) | Accepted; reverses AppSetting absorption of prefer-root; relates ADR-0016/0042/0046 |
| [0082](./0082-remaining-appsetting-catalog-preferences-ownership.md) | Remaining AppSetting catalog-adjacent prefs (`smartFacetMatch` / Healthy mode / probe hints) | Accepted; completes ADR-0081 §6; schema 8; relates ADR-0016/0046/0081 |
| [0083](./0083-home-resource-alerts-driven-by-probe.md) | Home sync prompts use detected resources instead of elapsed time | Accepted; supersedes ADR-0020 stale-sync prompt and refines ADR-0021 probe delivery |
| [0084](./0084-agent-text-checks-have-a-dedicated-test-gate.md) | Agent-facing text checks have a dedicated test gate | Accepted; extends ADR-0018 domain taxonomy and gate topology for agent-text checks |
| [0085](./0085-resume-comic-progress-during-series-navigation.md) | Resume Comic progress during Series navigation | Accepted; supersedes ADR-0005 target page-1 rule for normal Series switches |
| [0086](./0086-remove-healthy-mode.md) | Remove Healthy mode end to end | Accepted; implementation #518; supersedes Healthy mode decisions in ADR-0058/0070/0082 |
| [0087](./0087-publication-date-recognition-reports.md) | Publication date recognition produces a reviewable report | Accepted; spec #705 with children #706–#712; research in `docs/research/2026-12-12-offline-publication-date-ocr-design.md`; extends ADR-0007/0018/0026/0057/0075 |
| [0088](./0088-checked-series-page-reorder.md) | 系列详情页重排时校验完整成员顺序 | Accepted; 取代 ADR-0006 的系列详情写入入口 |
| [0089](./0089-library-scoped-browse-preferences.md) | 按库保存浏览偏好 | Accepted; 保留 ADR-0081 的全局浏览外壳偏好 |
| [0090](./0090-background-library-sync-plans.md) | 后台生成并应用漫画库同步计划 | Accepted; 更新 ADR-0026 的写锁范围，保留 ADR-0073 的候选决策持久化边界 |
| [0091](./0091-shared-offline-publication-ocr-runtime.md) | Shared offline publication OCR runtime | Accepted; extends ADR-0087 and permits implementation before completing all platform measurements |

| [0092](./0092-unified-ci-and-workflow-entry-points.md) | Unified CI and workflow entry points | Accepted; supersedes ADR-0018 topology/naming and ADR-0084 standalone job naming |
| [0093](./0093-explicit-network-metadata-scraping.md) | 用户主动发起的网络元数据刮削 | Accepted；保留 ADR-0075 的本地 Provider 边界 |
| [0094](./0094-eromi-artifacts-with-stable-install-identity.md) | Eromi artifact names with stable installation and data identity | Accepted; refines ADR-0010 without changing its profile paths |
| [0095](./0095-manual-reading-status-and-duration-only-statistics.md) | Manual Comic reading status and duration-only statistics | Accepted; supersedes automatic Finished comic statistics and adds current-day duration |
| [0096](./0096-stable-metadata-chip-catalogs.md) | Stable metadata chip catalogs | Accepted; supersedes ADR-0077 name-as-identity decision |
