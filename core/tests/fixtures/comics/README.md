# Comic 压缩包测试样本

这些微型合成压缩包供 `hentai-core` 集成测试使用，不含第三方作品、私有图像或字体。

| 文件 | 格式 | 内容 |
|------|--------|----------|
| `sample-rar4.rar` | RAR 4 (store) | `001.jpg`=`page-one`, `002.jpg`=`page-two` |
| `sample-rar5.rar` | RAR 5 (WinRAR) | 上述两页及 `cover.jpg`=`cover-bytes` |
| `image-rar4.rar` | RAR 4 (store) | 三张可解码的纯色 PNG，物理顺序为 `10.png`、`2.png`、`1.png` |
| `image-rar5.rar` | RAR 5 (store) | 与上一项相同的 PNG 字节和成员顺序 |

历史 `sample-rar5.rar` 由 `C:\Program Files\WinRAR\Rar.exe` 创建；`sample-rar4.rar` 手写 store 格式（WinRAR 7 无法创建 RAR4）。这两项的图像扩展名内容实际为占位文本，用于成员读取和损坏图像检查，不能证明成功解码。

新的 `image-rar*.rar` 由本目录的 `generate_image_rars.py` 使用 Python 标准库创建；生成器和原始像素遵循仓库许可证，不使用 WinRAR、RAR 压缩算法或外部资产。RAR5 store 头依据 [RARLAB 格式说明](https://www.rarlab.com/technote.htm)，RAR4 store 头沿用已有合成样本的布局。运行 `python core/tests/fixtures/comics/generate_image_rars.py` 可重建并打印 SHA-256。

当前固定样本使用 Python 3.13.9 / zlib 1.3.1 生成；更换 zlib 后 PNG 压缩字节可能变化，须核对样本哈希及测试中的 PNG 哈希，不能仅按像素相同更新预期值。

三张 PNG 分别为 `1.png`（4×6，红色）、`2.png`（6×8，绿色）、`10.png`（8×10，蓝色）。`recognition_page_access` 将两种版本分别作为 `.rar` 和 `.cbr` 读取，检查自然排序后的末尾页顺序、完整 PNG 哈希、尺寸和像素、原压缩包不变及既有 Reader 会话不变。

覆盖范围仅为无压缩、无加密、单卷 RAR4/RAR5 的读页与解码；不代表压缩、solid、分卷、加密 RAR 的验收，也不代表 OCR 模型推理或 RAR/CBR 元数据嵌入支持。
