# Eromi

基于 Flutter 的漫画阅读与管理应用，面向个人库（本地文件夹根或用户自建 WebDAV），聚焦阅读体验与库管理。公开品牌现为 **Eromi**（曾用名 Hentai Library）；Dart 包和自有程序产物采用 Eromi 命名；仓库、已安装应用标识和现有数据目录保持不变。

## 屏幕截图

| 漫画库（桌面 / 紧凑） | 设置（桌面 / 紧凑） | 阅读历史（桌面 / 紧凑） |
| --- | --- | --- |
| ![漫画库桌面](static/screenshot/image_2.png) | ![设置桌面](static/screenshot/image_3.png) | ![阅读历史桌面](static/screenshot/image_5.png) |
| ![漫画库紧凑](static/screenshot/image_1.png) | ![设置紧凑](static/screenshot/image_4.png) | ![阅读历史紧凑](static/screenshot/image_6.png) |

## 核心功能

### 阅读器

- **资源格式**：图片目录、`ZIP` / `CBZ`、`EPUB`、`PDF`；`RAR` / `CBR`、`7Z` / `CB7` 已识别并纳入同步
- **图片格式**：`JPG`、`PNG`、`WebP`、`BMP`、`GIF`
- **阅读模式**：单页翻页、双页、Webtoon 纵向卷轴
- **阅读增强**：相邻页预加载、翻页模式自动播放、全屏阅读、阅读进度与历史记录
- **系列阅读**：在系列内切换上下卷；支持无痕阅读（不写入历史）

### 书架与库管理

- 多 Library：每个库一个根（本地文件夹，或用户自建 WebDAV）
- 按库扫描与同步（本地可离线阅读；WebDAV 需网络）
- 自定义元数据（作者、标签、内容分级、首发日期）
- 离线发布日期识别：单本在元数据日期字段旁一键识别，首次自动准备模型，完成后只显示日期候选，选中填入草稿、保存后生效；切换页面可恢复识别状态和 30 分钟内的结果；多选或整库可检查末尾页（默认 10 页），保存证据报告供确认。首次下载模型后可离线运行；批量识别不会自动覆盖已有日期或锁定字段，详见[模型准备与验证](docs/engineering/publication-date-ocr.md)。

  OCR 已在 Windows、Android 模拟器和 Linux（WSL）完整应用中通过本机流程验证；macOS/iOS 运行实测按授权延期，完整发行包兼容性验收仍在进行。识别到日期不等于获得自动写入资格，含义不明确的日期可在报告中人工确认。
- 文件元数据写入：按本地库开启后，自动将元数据写入图片目录、ZIP/CBZ、7Z/CB7、EPUB 或 PDF 原文件；首页「媒体」可查看状态。默认关闭，RAR/CBR 暂不支持写入。
- 创建系列管理相关漫画
- 自动系列推断
- 漫画库筛选：年龄限制、媒体类型（PDF / EPUB / 压缩包）、排序

## 支持平台

| 平台    | 支持情况 |
| ------- | -------- |
| Android | ✅       |
| iOS     | ✅       |
| Windows | ✅       |
| macOS   | ✅       |
| Linux   | ✅       |

## 协作建议

本仓库为 **Monorepo**：Flutter 应用在 `app/`，Rust 核心位于 `core/`。

贡献者与 Agent 的领域用语以根目录 **`GLOSSARY.md`** 为准（下文「书架」等为用户向口语，不用于 issue/PR/代码注释中的领域概念）。文档地图见 **`CONTRIBUTING.md`**。

### 首次 / clone 后初始化

Cargokit 通过 `app/rust_builder/rust` 链接到 `core/crates/flutter` 来编译 Rust；该链接不会提交到 Git，需本地创建一次：

```bash
# 仓库根目录（Linux / macOS / Windows Git Bash）
./scripts/setup-dev.sh
```

脚本会：

1. 创建 `app/rust_builder/rust` → `core/crates/flutter` 的符号链接（Windows 为 junction）
2. 下载 pdfium 等原生依赖到 `core/vendor/`

仅需链接、跳过依赖下载时：`./scripts/setup-dev.sh --skip-native-deps`。

### 工具链

- Flutter / FRB 工具链版本以 `.github/actions/setup-flutter-frb/action.yml` 为准，本地与 CI 对齐；Dart SDK 下限见 `app/pubspec.yaml`，依赖版本由 `app/pubspec.lock` 固定。
- 工程指南见 [docs/engineering](docs/engineering/README.md)，长期维护脚本见 [scripts](scripts/README.md)。

### 日常开发

```bash
cd app
flutter pub get
dart run build_runner build  # 仅当 Freezed / @Riverpod 等输入有变化时运行
dart format .
flutter analyze
flutter test
flutter run -d windows   # 或其他平台
```

WSL 上跑 Linux 桌面目标时，WSLg 的 Wayland 常因协议错误导致窗口秒退；Linux runner 会在 WSL 下默认改用 X11（也可用 `GDK_BACKEND=x11 flutter run -d linux`）。

- PR 硬门禁与 Nightly：GitHub Actions（见 `docs/engineering/gate.md`）
- 合并前若改了 UI 或怀疑 widget 回归，再跑全量：`cd app && flutter test`
- 仅在修改 Freezed / `@Riverpod` 等 `build_runner` 输入后运行 `build_runner`（业务持久化在 Rust/SeaORM，无 Drift DAO；不要为刷新无关 `theme_tailor` 输出而全量重建）
- PR 说明使用仓库 [PR 模板](.github/pull_request_template.md)（Summary / Evidence / Merge danger）
