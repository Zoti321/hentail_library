# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- Snackbar 在 expanded+ 窗口中改为主内容区底部左对齐，随消息长度调整宽度（上限 560 逻辑像素），并避开常驻导航。
- 暂时隐藏合集相关 UI 入口，保留功能与数据供后续完善；桌面窗口控制按钮移除悬浮提示，保留无障碍标签。
- 首页库同步提醒改为依据目录探测到的新增或变更资源，不再仅按距上次同步时间提示。

## [0.3.0] - 2026-10-01

### Added

- Author Smart facet match：多信号源独立计分排序 (#195)
- 首页多库重构、资源探测与漫画元数据批量编辑 (#188–#191)
- 元数据备份/导入与应用数据清除

### Changed

- Gate 基础设施、MVVM 重构与门禁修复

### Fixed

- 更新 Dialog 修复
- Nightly #7 批量编辑 dialog 测试失败

## [0.2.6] - 2026-09-17

### Added

- Path migration、Named facet 续载与 Auto-play（#111–#113）

## [0.2.5] - 2026-09-11

### Added

- 库/阅读器/管理页功能集成（#97–#101）
- CI 硬门禁、FRB 契约测与共享 harness（#106）

### Fixed

- 库同步/启动扫描、搜索与阅读器跳页体验问题（#90–#95）

## [0.2.4] - 2026-09-06

### Added

- 系列元数据 UX、拼音匹配与 Smart facet match（#82–#88）

## [0.2.3] - 2026-09-05

### Added

- 元数据扩展、命名 facet 与 UI 流畅度改进
- Android APK 构建工作流

### Fixed

- Android 移动端问题
- 系列切卷后页码跳转 UI 与图片不同步

## [0.2.2] - 2026-08-19

### Added

- 多 Library、WebDAV 远程库与侧栏 Libraries 重构
- 从 EhTagTranslation 导入中文标签字典

### Changed

- 库页名称自然排序与卡片封面 letterbox

## [0.2.1] - 2026-08-04

### Added

- 阅读封面设置、库搜索增强与管理页/Dialog UI 统一
- 格式分组配置、移动端 RAR/CBR、库筛选

### Fixed

- 库页封面视口崩溃
- 元数据锁/刷新与阅读会话统一

## [0.2.0] - 2026-07-17

### Added

- 公开功能里程碑 tag（该版本无独立 GitHub Release 说明）

## [0.1.1] - 2026-07-09

### Fixed

- 早期修补 tag（该版本无独立 GitHub Release 说明）

## [0.1.0] - 2026-07-07

### Added

- 项目初始版本 tag

[Unreleased]: https://github.com/Zoti321/hentail_library/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/Zoti321/hentail_library/compare/v0.2.6...v0.3.0
[0.2.6]: https://github.com/Zoti321/hentail_library/compare/v0.2.5...v0.2.6
[0.2.5]: https://github.com/Zoti321/hentail_library/compare/v0.2.4...v0.2.5
[0.2.4]: https://github.com/Zoti321/hentail_library/compare/v0.2.3...v0.2.4
[0.2.3]: https://github.com/Zoti321/hentail_library/compare/v0.2.2...v0.2.3
[0.2.2]: https://github.com/Zoti321/hentail_library/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/Zoti321/hentail_library/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/Zoti321/hentail_library/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/Zoti321/hentail_library/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/Zoti321/hentail_library/releases/tag/v0.1.0
