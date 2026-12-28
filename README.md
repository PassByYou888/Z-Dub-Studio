# Z-Dub Studio

> Z 系开源工具导航：Z 系工具链 · 桌面工作台 · 本仓库文档见 [`docs/PRODUCT.md`](docs/PRODUCT.md)

**本地视频翻译配音工作台（Windows 桌面）：在本地完成“语音识别 → 翻译 → 配音 → 字幕 → 导出成片”。**

- 中文：README.md | English: [README_en.md](README_en.md)
- 产品定义：[docs/PRODUCT.md](docs/PRODUCT.md)
- 复用审计（A0）：[docs/REUSE_AUDIT.md](docs/REUSE_AUDIT.md)
- 架构：[docs/architecture.md](docs/architecture.md)
- 设计与界面：[docs/DESIGN.md](docs/DESIGN.md) · [docs/UI_DESIGN.md](docs/UI_DESIGN.md)
- 验证记录：[docs/verification.md](docs/verification.md)

## 当前阶段

- A0（立项与复用审计）：已完成，见 `docs/REUSE_AUDIT.md`。
- A1（真实纵向切片）：已完成，脚本 `tools/zub_slice.py`，结果与耗时见 `docs/verification.md`。
- A2（Lazarus/FPC 桌面 UI）、A3（MCP/CLI/打包）、A4（正式开源发布）：待确认后实施。

## 一句话定位

给有视频翻译需求的人，一个在本地就能把视频做成“翻译配音 + 字幕成片”的 Windows 桌面工具；同时提供 CLI 与标准 MCP API，方便自动化与智能体调度。

## 首版范围

- 导入常见视频/音频文件。
- 语音识别：zASR-WhisperCPP（本地 Whisper large-v3-turbo GGML）。
- 翻译：CTranslate2 + OPUS-MT（en→zh / zh→en 中英互译优先）。
- 配音：zTTS-Kokoro（Kokoro-82M 多语言 ONNX，CPU）。
- 字幕：由 ASR 时间段生成 SRT，后续在桌面 UI 中查看与微调。
- 导出：MP4（配音 + 软字幕）、SRT、工程文件。
- 任务队列：最多 3 个任务，失败可重试，显示进度、日志、错误、输出目录。
- CLI 与标准 MCP API（A3）。

明确不做：口型同步、直播实时翻译、20 种语言、20 个 TTS 引擎、复杂剪辑器、移动端首发、多主题与大量 Demo 截图、空壳页面。

## 复用原则

不重写底层模型，不复制单后端仓库；本仓库只做产品组合层与交互层，复用 Z 系已有的语音识别、翻译、配音、媒体处理组件。

## 许可

本仓库原创代码与文档：Apache-2.0，见 [LICENSE](LICENSE)。第三方组件与模型许可见 `THIRD_PARTY_NOTICES.md`（A4 补齐）与各上游仓库。