# ADR-0028: 设计系统主骨架（ThemeExtension + theme_tailor + Widgetbook）

## Status

Accepted

> **实现修订（2026-11-11，#495 / ADR-0044）**：主题仍单源，仍由 `buildAppTheme` 装配；物理位置从 `shared/ui/theme` 迁到 `design-system/theme`（`lib/design-system/`）。下文 `shared/ui/theme/` 路径按此阅读。 Current implementation uses ReaderColorScheme/context.reader; the older HentaiColorScheme/context.hentai naming is superseded by later ADRs.

## Context

应用需要可演进的桌面风格定制 UI，但间距、语义色、阴影与动效 token 分散在主题与组件中；手写 `ThemeExtension` 的 `copyWith` / `lerp` 随字段增多易漏改。产品仍以单壳响应式 shell 为主（见 `docs/engineering/design-system.md`），不引入整包 M3 UI Kit，也不在阶段一抽取独立 `packages/design_system`（与 #227 一致）。

## Decision

1. **模块边界**（`app/lib/design-system/theme/`）：`color/`（M3 `ColorScheme` + `ReaderColorScheme`）、`tokens/`（spacing/radius/typography/layout、shadow、motion）、`extensions/`（`context.tokens` / `shadows` / `motion` / `reader`）、`theme.dart` 内 `buildAppTheme` 为唯一装配入口。
2. **theme_tailor**����� `ThemeExtension`��`AppThemeTokens`��`AppShadowTokens`��`AppMotionTokens`������� `ReaderColorScheme`��д���������� `*.tailor.dart` �ύ�ֿ⣬������ `gate-codegen-drift` / `build_runner` �Ž���
3. **Color layers**: Flutter `ColorScheme` plus the current reader-specific `ReaderColorScheme` are registered in `ThemeData.extensions`; consumers use `context.reader`.
4. **阴影**：命名预设集中在 `AppShadowTokens`（颜色仍可与语义色同步）；组件逐步改用 `context.shadows`，不要求单次 PR 改完全部 call site。
5. **Widgetbook**：`app/widgetbook/main.dart` 为 dev-only 入口（不在 `lib/` 内，避免生产包依赖 widgetbook），不进 `app/test/gate/manifest.txt`；手动维护目录树（不依赖 Widgetbook 黄金图 CI）。
6. **测试缝**：扩展 `buildAppTheme` 契约测试（extensions 非空、spacing/radius 抽样、语义色关系、shadow/motion 存在）；可选 `lerp` 抽样；不测生成代码行级细节（ADR-0018 快轨）。

## Consequences

### Positive

- Token 与预览基础设施可演进，Agent 与人类共享同一 `buildAppTheme` 缝。
- 与 ADR-0027 shared UI 边界一致，无需独立 design_system 包即可落地。

### Negative

- `build_runner` 全量扫描仍包含 widgetbook_generator（dev）；若构建变慢可后续用 `build.yaml` 收窄。
- Historical `colorScheme.hentai` call sites were migrated toward the current `context.reader` / theme-extension path; the historical migration cost remains context, not a live requirement.

## References

- GitHub #227
- `docs/engineering/design-system.md`
