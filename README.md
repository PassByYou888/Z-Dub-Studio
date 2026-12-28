# Z-Dub Studio

**本地视频翻译配音工作台（Windows 桌面 + CLI + MCP）：在本地完成“语音识别 → 翻译 → 配音 → 字幕 → 导出成片”。**

- 中文：README.md | English: [README_en.md](README_en.md)
- 产品定义：[docs/PRODUCT.md](docs/PRODUCT.md)
- 复用审计：[docs/REUSE_AUDIT.md](docs/REUSE_AUDIT.md)
- 架构：[docs/architecture.md](docs/architecture.md)
- 设计与界面：[docs/DESIGN.md](docs/DESIGN.md) · [docs/UI_DESIGN.md](docs/UI_DESIGN.md)
- CLI：[docs/CLI.md](docs/CLI.md) · MCP：[docs/MCP_API.md](docs/MCP_API.md)
- 验证记录：[docs/verification.md](docs/verification.md) · 兼容性：[PLATFORM_COMPATIBILITY.md](PLATFORM_COMPATIBILITY.md)

## 真实界面截图

| 主窗浅色 | 主窗深色 |
|---|---|
| ![主窗浅色](docs/screenshots/main_light.png) | ![主窗深色](docs/screenshots/main_dark.png) |
| 运行中 | 失败重试 |
| ![运行中](docs/screenshots/running_light.png) | ![失败态](docs/screenshots/error_state.png) |

设置窗（深色，路径演示遮罩）：![设置窗](docs/screenshots/settings_dark.png)

## 当前阶段

- A0（立项与复用审计）：已完成。
- A1（真实纵向切片）：已完成，18 秒公开片段 28.4 秒跑通 ASR→翻译→配音→字幕→MP4。
- A2（Lazarus/FPC 桌面 UI）：已完成，`.lfm + .pas` 成对、浅/深双主题、`--smoke` 20/20、`audit_repo.py` 纯代码 UI = 0。
- A3（CLI / MCP / 打包 / 安装与更新中心登记脚本）：已完成，真实 CLI 与 MCP 端到端通过。
- A4（正式开源发布与双平台/站内推送）：进行中。

## 快速开始（Windows）

1. 准备组件：FFmpeg/FFprobe、zASR-WhisperCPP（模型与运行时数据根）、CTranslate2 翻译环境（OPUS-MT en-zh / zh-en）、zTTS-Kokoro（Kokoro-82M 多语言 ONNX 模型）。路径与部署说明见 `docs/PRODUCT.md`、`docs/REUSE_AUDIT.md`。
2. 复制 `config/settings.ini.example` 为 `bin/settings.ini`，填写本机路径。
3. 检测组件：

```powershell
python tools\zdub_cli.py deps
```

4. 启动桌面工作台（构建见下）或直接用 CLI / MCP：

```powershell
bin\zdubstudio.exe
python tools\zdub_cli.py run --input demo.mp4 --target-lang zh --voice 3 --outdir out\demo
python tools\zdub_cli.py mcp-config
```

## 桌面 UI 主流程

添加视频 → 选源语言（默认自动检测）、目标语言（默认中文）、音色（默认 3 号中文女声）→ 开始处理 → 查看进度/阶段/日志/字幕时间轴 → 导出 SRT 或打开输出目录；失败可重试，处理中可停止。

## 从源码构建

- 依赖 Lazarus 4.8 / FPC 3.2.2、pmmake（加入 PATH 或设置 `ZUB_PMMAKE`、`ZUB_LAZBUILD`）。
- `powershell -File scripts\build_gui.ps1` 生成 `bin\zdubstudio.exe`。
- `powershell -File scripts\package.ps1` 生成 Windows x64 便携 ZIP 与 SHA-256。
- `powershell -File installer\install.ps1 -SuiteRoot <套件根>` 安装并登记到 Z-UpdateCenter 的 `data\installed.json`。

## 首版范围

- 语音识别：zASR-WhisperCPP（Whisper large-v3-turbo GGML）；翻译：CTranslate2 + OPUS-MT（en↔zh）；配音：zTTS-Kokoro；字幕：由 ASR 时间段生成 SRT；导出：MP4（配音 + 软字幕）、SRT、工程 JSON。
- CLI 与标准 MCP stdio（`initialize` / `ping` / `tools/list` / `tools/call`）。
- 明确不做：口型同步、直播实时翻译、多语种大而全、复杂视频剪辑器、移动端首发。

## 复用原则

不重写底层模型，不复制单后端仓库；本仓库只做产品组合层与交互层，复用 Z 系已有的语音识别、翻译、配音、媒体处理组件。

## 许可

本仓库原创代码与文档：Apache-2.0，见 [LICENSE](LICENSE)。第三方组件与模型许可见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与各上游仓库。