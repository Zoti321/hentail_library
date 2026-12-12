# ADR-0027: Flutter UI Shell / Layout / Component 四层与 shared 依赖边界

## Status

Accepted

## Current implementation (ADR-0044 / ADR-0051)

The four-layer intent remains, but the physical design-system lane now lives under `app/lib/design-system/`; shared shell composition remains under `app/lib/shared/ui/shell/`, with `ResponsiveAppShell` consuming an injected navigation slot. The former bootstrap composition-root wording is historical: current feature bindings are assembled under `app/lib/composition/`, including the `library_admin` shell-slot override.

`app/test/design-system/design_system_boundary_test.dart` and `design_system_dependency_policy_test.dart` enforce the portable UI dependency graph, the single explicit `design_system.dart` entry, and host-provided localization. `app/test/architecture/clean_architecture_dependency_test.dart` and `module_boundary_test.dart` enforce recursive layer direction and public-only cross-feature edges; `test/design-system` is selected by the hard gate manifest. These checks cover lexical/dependency boundaries, while visual acceptance and complete runtime shell behavior remain review concerns.

> **ADR-0051 修订（2026-11-12）**：组合根迁到 `lib/composition/`；owner `data/` 迁为 `infrastructure/`；共享协作签名在 `shared/application/contracts/`，Riverpod 适配在 `shared/presentation/providers/`。内层以递归 import/export 门禁为准；下文旧目录是历史语境。

## Context

Flutter 侧已有单响应式 App shell、Fluent 风格设计系统（`shared/ui/widgets`）与 MVVM（ADR-0017）。实践中 Shell 编排、Layout 辅助与 feature 侧栏逻辑分散在 bootstrap、shared navigation 与 library_admin；部分 shared 组件反向 import feature（导航表、库排序控件、卡片删除流等），导致设计系统无法独立门禁测试，且 Agent 难以判断新 UI 应落在哪一层。

产品术语在 `GLOSSARY.md` 中区分 **App navigation rail**（MD3E shell 主导航 + 库 flyout）与 **Settings list–detail**（非应用导航）。ADR-0020 将 **Library sync / 库 CRUD** 收敛到 **Home「我的漫画库」** 与 shell 级自动调度。

## Decision

### 1. 四层 UI 模型（与 MVVM 并存）

| 层 | 职责 | Riverpod / feature |
|----|------|-------------------|
| **Shell** | 应用外框：标题栏、App sidebar 槽、drawer、路由 body、shell 级全局反馈挂载 | 仅消费 App preference 等经 bootstrap 注入的参数；不 import feature |
| **Layout** | 断点、度量、sliver 数学、**页面模板**（Catalog/Detail 等 slot 组合） | 无业务 ViewModel |
| **Component** | 按钮、表单壳、卡片壳、对话框壳 | 无 feature import；命令经 callback 注入 |
| **Feature composition** | 页面、Home 库管理区块、元数据编辑器等 | ViewModel + Repository 编排（ADR-0017） |

MVVM 规则不变：View 不直接调 Repository。Shell/Layout/纯 Component **不应** `ref.watch` feature ViewModel；feature 专用表面留在 feature 或经 Facade/callback 注入。

### 2. 物理目录约定

- **Shell**：`app/lib/shared/ui/shell/`（含 App sidebar 导航展示模型，如 `ShellNavItem`）
- **Layout**（含原 responsive 页面模板）：`app/lib/shared/ui/layout/`；多 feature 共用模板以 `page_`、`catalog_`、`detail_` 等为文件名前缀；仅单页使用的组合块留在对应 feature，避免 `library_` 等领域前缀挂在 shared
- **UI models**：`app/lib/shared/ui/models/` — 组件入参/展示用纯值（封面图源、封面 UI 状态等），**不是** FRB 或 domain 的 DTO
- **Motion（实现）**：`app/lib/shared/ui/motion/` — 路由过渡、reduced-motion 运行时辅助；**时长/曲线 token** 仍在 `shared/ui/theme/tokens`（`AppMotionTokens`、`context.motion`，ADR-0028）
- **Foundation pointer**：`app/lib/shared/ui/widgets/foundation/` — 最小点击区域、tooltip 等待、指针激活后 unfocus 等，**不属于** motion
- **跨 feature UI 命令类型**：`shared/domain/ports/`（含 `BuildContext` 的契约，如 `AuthorDetailPort`）及 `shared/domain/library/comic_detail_return_series_port.dart`；**不再**使用 `shared/application/ports/`（#434）。`library_admin` 的库管理命令（`LibraryManagementPort`）真源在其 `public/ui/`，`shared` 侧只留仅含 `BuildContext` 的 `LibraryBrowseFallbackPort`（#530）。其他 feature **import** owner `features/<id>/public.dart`；`shared/di` 声明 Provider token，bootstrap 注入实现（ADR-0034）
- **Component**：`app/lib/shared/ui/widgets/`（按类目）
- **bootstrap**：应用入口、路由表、将 feature 实现注入 Shell 插槽的**组合根**（composition root）
- **库管理 UI** 留在 **library_admin**（`HomeLibraryManagementPanel` @ Home；`production_shell_adapters` 供 rail flyout）；**不**再使用 legacy `LibrariesAppSidebar` 注入 `DesktopSidebar`。
- **组合根** 为 bootstrap 的 `ApplicationShell`（MD3E `ResponsiveAppShell` + navigation slot）。

### 3. 依赖门禁

`shared/ui/widgets`、`shared/ui/layout`、`shared/ui/shell`、`shared/ui/motion` 禁止 import `package:.../features/`。已知违规以 gate allowlist 记录，每张收敛票必须缩小 allowlist（expand-contract）。测试缝与 ADR-0018 gate tier 对齐。

### 4. Settings 与 Reader

Settings list–detail 与 Reader 路由仍隐藏 App sidebar/drawer（现有行为）；不在本 ADR 变更信息架构。

## Consequences

### Positive

- Shell/Layout/Component 边界可文档化、可门禁，利于 Agent 与人类维护。
- Libraries 域 UI 与 `GLOSSARY.md` / ADR-0009、ADR-0020 一致。

> **实现修订（2026-11-03）**：生产 shell 为 MD3E rail；`shared/ui/widgets/navigation/desktop_sidebar.dart` 保留为通用组件（可选 `librariesSectionBuilder`），**无** production 库管理分区注入。

### Negative

- bootstrap 组合根略增（`ApplicationShell` + `AppShellSidebarSlot` 显式契约）。
- 卡片、对话框等需逐步改为 callback 或 feature 包装，短期 allowlist 维护成本。

> **实现修订（2026-11-02）**：跨 feature UI 命令契约目录由 `shared/application/ports/` 收敛至 `shared/domain/ports/` + owner `public/`（ADR-0034）；本节 Shell/Layout 禁止 feature import 不变。

## References

- ADR-0017 — MVVM 与 View/Repository 边界
- ADR-0018 — Gate 测试缝
- ADR-0020 — Home 库管理与 shell 级调度
- ADR-0034 — feature public API 与 cross-import
