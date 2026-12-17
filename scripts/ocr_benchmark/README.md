# 离线 OCR 比较语料与评分

用于 #712 的引擎比较和 #711 的真实平台验收准备。Python 工具生成合成图片、评分和比较已导出的识别结果，不调用 OCR。真实生产引擎运行入口与重复测量方法见 [基准指南](../../docs/engineering/publication-date-ocr-benchmark.md)。工具存在不代表任何平台验收通过。合成正文按仓库 MIT 许可证分发；不附带字体或第三方作品图片。

先选择包含中日英字符的合法本地字体，并检查生成图片是否存在缺字方框。使用固定 Pillow 版本和同一字体生成一次，之后将**同一组 PNG 和 images.json**用于所有引擎及平台。字体哈希、Pillow 版本和每张图片哈希记录在清单中。不要为某一路线单独调整预处理预算。

```powershell
uv run --with pillow==12.0.0 python scripts/ocr_benchmark/benchmark.py generate --font C:/Windows/Fonts/msyh.ttc --output C:/Temp/eromi-ocr-corpus
python scripts/ocr_benchmark/benchmark.py score --images C:/Temp/eromi-ocr-corpus/images.json --results C:/Temp/windows-route-results.json --output C:/Temp/windows-route-summary.json
python -m unittest discover -s scripts/ocr_benchmark -p test_benchmark.py
```

输出目录必须尚不存在，防止覆盖后混用新旧图片。脚本不会删除文件；测试文件留在系统临时目录供手动清理。18 个样本涵盖中日英、日文竖排、旋转、倾斜、低分辨率、模糊、初版与再版混杂、翻译/扫描/印刷日期、冲突、年月/年份、非法日期、错误上下文和无日期。此处 `eligible` 只表示**语义上存在唯一明确的完整初版日期**，不能替代生产流程对字段锁、旧值、资源版本和取消状态的写入检查。日文竖排样本含汉字数字，应记录实际支持情况。

导出 JSON 格式如下；`results` 必须包含全部样本，每个 ID 恰好一条。`images_manifest_sha256` 是 images.json 文件原始字节的 SHA-256。不可将 oracle 正文复制成真实引擎结果。`raw_text` 保留引擎原文；失败也记录一条 `failed`，不要遗漏。`date` 为完整 ISO 日期或 null；只有 `eligible` 可以携带日期。

```json
{
  "images_manifest_sha256": "<SHA-256>",
  "platform": "windows",
  "os_version": "<measured system version>",
  "device": "<CPU, RAM and device>",
  "backend": "<actual backend>",
  "engine_version": "<actual runtime version>",
  "model": "<model identifiers, versions and checksums; or OS-managed model provenance>",
  "results": [
    {
      "id": "en-first",
      "raw_text": "<actual engine output>",
      "classification": "eligible",
      "date": "2022-06-17",
      "latency_ms": 123.4
    }
  ]
}
```

分类由同一个日期规则实现根据真实 OCR 输出产生，或按固定人工标注流程复核；**不能直接读 oracle 填分类**。评分分别报告字符错误率、完整语义正确数、错误可填日期数、漏识别完整日期数、待确认/失败数，以及均值和 nearest-rank P95 耗时。字符错误率使用 NFKC 标准化并忽略空白，保留标点，可能大于 1；引擎置信度不参与跨引擎评分。`unresolved` 包含正常保守判断和漏识别，必须结合逐项结果分析。

导出格式可以附加其他顶层测量信息，评分会原样保留。每个平台、每条路线应另存原始 observation/可用区域与变换、冷启动/预热状态、重复次数、模型准备与损坏/缺失重试、断网验证、取消、内存峰值、下载/安装大小、OS/API 下限、打包/签名/ABI、许可证和更新义务。保留原始测量文件，并注明测量方法。单次 18 页的 P95 只是该次样本统计，不是性能承诺。

后续比较可使用同一批固定图片与预算，评估成熟后处理或其他本地后端。已选 PaddleOCR/ONNX 路线与 Apple 实测延期的授权见 ADR-0091；缺少平台或设备证据时保持 unknown，不把工具或已有路线当作五平台比较完成。文档依据见 [研究笔记](../../docs/research/2026-12-12-offline-publication-date-ocr-design.md)。

重复测量的 schema 2 产物也使用 `score` 命令，分别报告冷 worker 和热 worker 的候选命中、漏候选、意外候选、错误自动资格、待确认及执行失败；`compare --left <a.json> --right <b.json> --images <images.json> --output <comparison.json>` 校验相同图片哈希和重复预算，再按样本与轮次配对。保留 schema 1 输入兼容性。
