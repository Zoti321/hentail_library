# MD3E Widgetbook（dev-only）

入口：`flutter run -t widgetbook/main.dart`

页面与共享组件预览使用同一主题装配。通过 Viewport、Light/Dark、Locale（中文/English）、Text scale（1–2 倍）与 Reduced motion 检查布局、操作分组和焦点；保留手机窄屏及桌面宽屏检查。页面级自动布局矩阵位于 `test/md3e/pages/visual_hierarchy_matrix_test.dart`，设置 `--dart-define=EROMI_HIERARCHY_CAPTURE_DIRECTORY=<绝对目录>` 可导出静态 PNG 供前后对比。静态渲染与 Widget tests 不代表交互视觉、系统 DPI 或 IME 验收已完成。

## 目录

| 路径 | 用途 |
|------|------|
| `main.dart` | Widgetbook 入口 |
| `catalog/` | 组件树定义（`md3e_widgetbook_directories.dart` 及 `part`） |
| `shell/` | App 壳、Viewport/Theme addon、Scope、本地化 |
| `hosts/` | 各 Lab 页面的 Widgetbook host（`*_lab_host.dart`） |
| `preview/` | 预览用假数据（`*_preview_data.dart`） |
| `lab/` | 与生产共享的 Lab 专用 UI/导航（非 Widgetbook 专有） |
| `lab/theme/` | Lab 主题 |
| `lab/pages/` | Lab 整页（如库浏览） |
| `lab/navigation/` | Lab 内路由/转场 |
| `lab/data/` | Lab 导航用静态数据 |

改 `catalog/md3e_widgetbook_directories.dart` 时请同步 `docs/html/widgetbook.html`（见 ADR-0030）。
