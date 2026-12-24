# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- 漫画支持手动设置想读、在读、读过、搁置或抛弃，并可在资源库筛选；阅读进度与同步不会修改个人状态。

### Changed

- 首页阅读统计突出今日阅读时长，保留累计时长，移除按末页自动判定的读完数。同一次打开的前台片段累计满十秒后全部计入，后台不计时，跨午夜按实际日期分配。
- 桌面提示统一延迟、主题与键盘行为；系列卡片提供更多菜单，资源库和阅读历史支持搜索快捷键，窄窗口搜索计数可换行。

## [0.5.1] - 2026-12-24

### Changed

- 统一 Dart 包、自有原生库及桌面程序的 Eromi 命名。Windows 新装默认进入 Eromi 目录，升级沿用原安装位置和数据；安装程序清理旧主程序与自有 DLL，并更新快捷方式。

## [0.5.0] - 2026-12-23

### Added

- 本地漫画库支持离线识别版权页上的首发日期。首次使用需下载模型，之后可按单本、多选或整库识别。批量任务可逐项核对证据，也可自动填入结果明确、日期为空且未锁定的条目。
- 条漫阅读模式支持自动滚动，可随时暂停、调整速度，应用会记住上次设置。
- 手动扫描单个漫画库时，可在后台生成同步计划，从首页重新打开或放弃。确认后复用扫描结果，若文件或目录记录已变更会提示重新扫描。
- 系列详情支持在当前分页内拖拽或使用键盘调整漫画顺序，并安全处理并发变更与保存失败。

### Changed

- 应用更名为 Eromi（原 Hentai Library），沿用原有安装标识和数据目录。
- 单本日期识别可在元数据编辑器的日期字段旁启动。选中候选日期后，点击保存才会写入。切换标签或关闭编辑器会保留识别进度，结果缓存 30 分钟，可主动重新识别。
- 日期识别报告分别显示候选、扫描完成度和文字警告，旧报告保留原始证据。识别任务显示模型下载进度，复用模型会话，按需创建图像以减少内存占用。
- 漫画库和图集库各自记住筛选、分组、排序和每页数量。升级时已有库沿用原设置，新建库使用默认值。
- 目录筛选面板直接展开分组和排序。无结果时可清除筛选，同时保留搜索词、分组和排序。
- 目录查询、首页统计和库提醒加载失败时，可在对应区域重试。隐藏提醒后立即收起，保存失败时恢复仍有效的提醒。
- 阅读器会标明加载失败的页码，可在原处重试该页。

### Fixed

- 取消日期识别后，任务不再进入后续处理阶段。
- 补齐 Linux 应用的 PDF 运行库打包，并优先加载桌面应用随包提供的 PDF 运行库，避免搬离开发环境后无法读取 PDF。

## [0.4.0] - 2026-12-05

### Added

- 新增图集库，可按目录扫描和同步图片，并用筛选、排序和分组浏览图集。
- 图集支持作品编目与阅读，可编辑作品标题、外链、标签、原作和角色关联；支持多选、合并、拆分、移动，以及回收站恢复和彻底删除。
- 新增压缩包导入，可导入 ZIP、RAR 和 7Z，查看进度与结果，并恢复或取消未完成的导入；重名文件会跳过，不覆盖已有文件。
- 新增媒体概览，查看资源数量、已知大小、未分类资源及回收站；可运行资源检查和查看只读对账结果。
- 新增同步计划审阅、歧义路径迁移确认，以及漫画永久删除前的影响预览。
- 新增漫画合集，可维护有序成员，并在跨库书架中只读浏览。
- 新增漫画库全文搜索，支持标题与标签匹配、高亮及无结果时的建议；系列内可拖拽调整漫画顺序。
- 新增元数据 JSON 导出、数据库快照、导入预览与确认，以及自动备份调度。
- 作者资料页改版，支持上传头像、编辑显示名和外链。

### Changed

- 阅读器统一五档缩放选项、支持设置翻页方向并调整条漫页边距；图集可按库内目录顺序前后切换。
- 更新阅读器、书库、媒体页和设置页的交互与布局。
- 暂停图集功能开发期间，暂时隐藏生产界面入口；相关模块与数据保留。
- 暂时隐藏合集入口，保留功能与数据，待后续完善。
- expanded+ 窗口中的 Snackbar 改为主内容区底部左对齐，宽度随消息长度调整（上限 560 逻辑像素），并避开常驻导航。
- 首页同步提醒改为依据目录探测到的新增或变更资源显示，不再只看距离上次同步的时间。
- 桌面窗口控制按钮不再显示悬浮提示，保留无障碍标签。

### Fixed

- 修复阅读器单双页切换、跳页和打开失败时的状态问题，并避免条漫布局下的顶栏崩溃。
- 修复搜索无匹配时误显示全部结果，以及提交搜索后结果和计数未及时更新的问题。
- 修复图集封面、缩略图和网格交互中的显示问题，以及媒体检查在空库中的残留结果。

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

[Unreleased]: https://github.com/Zoti321/Eromi/compare/v0.5.1...HEAD
[0.5.1]: https://github.com/Zoti321/Eromi/compare/v0.5.0...v0.5.1
[0.5.0]: https://github.com/Zoti321/hentail_library/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/Zoti321/hentail_library/compare/v0.3.0...v0.4.0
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
