# 变更记录 · Z-Dub Studio

## 0.3.0（2026-12-28）A3 工具化

- 新增 CLI：`tools/zdub_cli.py`（`deps`、`run`、`status`、`export-srt`、`mcp-config`、`selftest`）。
- 新增共享核心：`tools/zdub_core.py`（配置读取、组件检测、作业运行/状态/字幕导出）。
- 新增标准 MCP stdio 服务：`tools/zdub_mcp.py`（`initialize` / `ping` / `tools/list` / `tools/call`，5 个工具）。
- 新增真实端到端测试：`tests/mcp_e2e.py`（协议 11 项；含真实视频运行 19 项）。
- 新增 Windows 便携包构建 `scripts/package.ps1`、安装与 Z-UpdateCenter 登记脚本 `installer/install.ps1`、`installer/register_tool.ps1`、配置模板 `config/settings.ini.example`。
- 文档：`docs/CLI.md`、`docs/MCP_API.md`、`PLATFORM_COMPATIBILITY.md`、`THIRD_PARTY_NOTICES.md`、更新 `docs/architecture.md`、`docs/verification.md`、`README.md`、`README_en.md`、`llms.txt`。

## 0.2.0（2026-12-28）A2 桌面 UI

- Lazarus/FPC LCL 桌面界面：主窗 `TZubMainForm`（1280×820）与设置窗 `TZubSettingsForm`（820×664），`.lfm + .pas` 成对，浅/深双主题。
- 真实任务运行：进度条、阶段、耗时、日志、停止、重试、字幕时间轴、导出 SRT、打开输出目录、组件就绪提示。
- worker 进度事件：`tools/zub_slice.py` 支持 `--progress-file` 与 `--log-file`。
- `--smoke` 20 项检查、5 张 P0 截图、构建与截图脚本。

## 0.1.0（2026-12-28）A0 / A1

- 仓库骨架、产品/设计/架构/复用审计文档。
- `tools/zub_slice.py` 真实纵向切片：18 秒公开片段 → 语音识别 → 中英翻译 → 中文配音 → SRT → MP4（带配音与软字幕）。