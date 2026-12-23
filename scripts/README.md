# 维护脚本

在仓库根目录运行 Bash 脚本；Windows 使用 Git Bash。只保留开发环境与发布辅助工具。

PR Gate、Nightly（coverage / fuzz / miri）与 Release verify 只在 GitHub Actions 运行，入口在 [`.github/scripts/`](../.github/scripts/) 与对应 workflow，不提供本地门禁包装脚本。

- `setup-dev.sh`：首次开发环境初始化；组合 Rust 链接与原生依赖下载。参数见 `--help`。
- [`ocr_benchmark/`](ocr_benchmark/README.md)：生成合成版权页并评分离线 OCR 导出结果；真实引擎比较与五平台验收分别记录，工具本身不代表平台支持通过。
- `ocr_benchmark/package_inventory.py`：只读导出安装包、原生库及模型目录的字节数和哈希，记录 APK 中原生库的 ELF / ZIP 16 KiB 对齐事实；不代表安装体积或运行验收。
- `link-rust-builder.sh`：为 Cargokit 创建 Rust 链接；由 setup 和 `.github/actions/setup-flutter-frb` 共用。正确链接可重复执行；遇到其他已有路径会报错，需人工核对。Unix 用符号链接，Windows 用 junction。
- `extract-changelog-section.sh`：从 `CHANGELOG.md`（Keep a Changelog）提取指定版本段落正文；`Release` 发布说明必须有该段落，缺失则失败。
- `normalize-changelog-bullets.sh`、`strip-changelog-bullets.sh`：处理 GitHub `generate-notes` Markdown（标准输入）；后者用于 Release 正文尾部的 compare 链接等非条目部分。

原生依赖下载由 `core/vendor/fetch-native-deps.sh` 维护（全平台 Bash；需 curl/tar，以及 jq 或 python）。测试策略见 [gate.md](../docs/engineering/gate.md)，开发流程见 [贡献指南](../CONTRIBUTING.md)。
- `audit_agent_text.py`：盘点 agent-facing Markdown、技能、AGENTS 和 Cursor 规则，输出字节数、哈希和逐行候选分类；`--check-reviews` 只校验人工审查记录的源文件哈希和原文行，不写文件。
- `test_audit_agent_text.py`：验证盘点器的 Unicode 字节计数、技能发现和逐行记录。
- `check_agent_text_references.py`：检查 Git 可见的 agent-facing Markdown 相对链接；默认缺失链接失败，代码路径候选仅报告，使用 `--check-code-paths` 才升级为失败。
- `test_check_agent_text_references.py`：验证相对链接解析、外部 URL 忽略和缺失链接报告。
