# 平台兼容性 · Z-Dub Studio

状态：Windows x64 为主要验证平台；以下按实测情况如实标注，不夸大。

## 能力矩阵

- **LCL 桌面 UI（Windows x64）**：已实测，Lazarus 4.8 / FPC 3.2.2 / LCL Win32。
- **LCL 桌面 UI（Linux、macOS）**：未实测，未做 LCL GTK2 或 macOS 编译验证。
- **CLI `tools/zdub_cli.py`（Windows x64）**：已实测，真实 18 秒视频完整跑通。
- **CLI（Linux、macOS）**：未实测，纯 Python 标准库理论可运行，依赖同套外部组件。
- **MCP stdio `tools/zdub_mcp.py`（Windows x64）**：已实测，协议 11 项与真实运行 19 项通过。
- **MCP stdio（Linux、macOS）**：未实测。
- **流水线 `tools/zub_slice.py`（Windows x64）**：已实测。
- **模型与推理组件**：依赖本机已部署的 zASR-WhisperCPP、CTranslate2 OPUS-MT、zTTS-Kokoro 与 FFmpeg，未随仓库分发。

## 已知平台限制

- 桌面 UI 的 DPI 感知通过 `.lpi` 的 `UseXPManifest=True` 与 `XPManifest DpiAware=True/PM_V2` 声明；高 DPI 与多屏混合缩放未做实机矩阵验证。
- Win32 下深色主题的 `TMemo` 原生滚动条仍为浅色，属 LCL 原生控件限制。
- 桌面 UI 使用 LCL 控件与 Win32 窗口消息，暂不支持 Linux/macOS 原生构建；CLI 与 MCP 为纯 Python 标准库实现，跨平台移植时只需补齐各组件调用路径。
- 安装脚本（`installer/install.ps1`、`scripts/build_gui.ps1`、`scripts/package.ps1`）为 PowerShell，面向 Windows。

## 自包含核验

- 仓库不含模型、可执行文件、测试视频或本机盘符路径；配置模板为 `config/settings.ini.example`。
- 发布包（`release/dist/Z-Dub-Studio-*-win64.zip`）携带桌面可执行文件、Python 工具脚本、文档、模板与安装器；模型与第三方组件仍由用户按 `docs/PRODUCT.md` 在本机部署。