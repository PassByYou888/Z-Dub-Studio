# 架构设计 · Z-Dub Studio

本页如实记录当前已实现结构（A1 流水线、A2 桌面 UI、A3 CLI/MCP/打包）与尚未完成的主进程带子进程整改项。规范依据：`00_核心流程_Z系集成与APP主进程带子进程工艺.md`。

## 1. 当前已实现拓扑（A2 / A3）

```mermaid
flowchart TB
  subgraph Entry["入口层（各自独立进程）"]
    GUI["桌面 GUI zdubstudio.exe（LCL）"]
    CLI["CLI tools/zdub_cli.py"]
    MCP["MCP stdio tools/zdub_mcp.py"]
  end
  subgraph Shared["共享层"]
    CFG["bin/settings.ini 或 --config"]
    CORE["tools/zdub_core.py（配置/检测/运行/状态/导出）"]
    SLICE["tools/zub_slice.py 编排脚本"]
  end
  subgraph Workers["子进程与外部组件"]
    FF["FFmpeg / FFprobe"]
    ASR["zASR-WhisperCPP asr_lf_service.py"]
    CT2["CTranslate2 translate.py + OPUS-MT"]
    TTS["zTTS-Kokoro tts_lf_service.py"]
  end
  GUI --> CFG
  GUI -->|"TProcess 启动 worker，progress.jsonl 轮询"| SLICE
  CLI --> CORE
  MCP --> CORE
  CORE --> CFG
  CORE -->|"subprocess + 日志文件"| SLICE
  SLICE --> FF
  SLICE --> ASR
  SLICE --> CT2
  SLICE --> TTS
```

- **桌面 GUI**：`app/zdubstudio.lpr` + `src/zub.mainform.lfm/.pas` + `src/zub.settingsform.lfm/.pas`；主进程持有 UI 与任务队列（最多 3 个任务），通过 `TProcess(poNoConsole)` 启动 `tools/zub_slice.py`，worker 写 `progress.jsonl` 与 `worker.log`，GUI 用 400 ms `TTimer` 轮询，停止时用 `taskkill /PID /T /F` 终止进程树；进程退出时清理运行中的任务。
- **CLI / MCP**：`tools/zdub_cli.py` 与 `tools/zdub_mcp.py` 均调用 `tools/zdub_core.py`；`run_job` 以子进程启动 `zub_slice.py` 并等待退出或超时强杀，返回产物路径、字幕与阶段摘要；MCP 为逐行 JSON-RPC 2.0，stdio 单连接。
- **流水线编排**：`tools/zub_slice.py` 顺序调用 FFmpeg 抽音频、zASR `--selftest`、CTranslate2 `translate.py`、zTTS `--selftest`、SRT 生成与 FFmpeg 封装；全部输入/输出/组件路径由参数或 `settings.ini` 显式传入，不写死盘符。
- **数据与隐私**：素材、模型、输出均在本机；仓库不含盘符、机器名、账号、令牌；GUI 与 MCP 只读取配置中指定的本机路径。

## 2. 与刚性工艺的差距（如实记录，待整改）

按 2026-12-27 工艺要求，多进程集成应为主进程经 **zShell** 操控子进程、进程间走 **LingoFuse**。当前实现尚未达到该要求：

1. GUI 与 CLI/MCP 仍直接使用 `TProcess` / Python `subprocess` 启动子进程，尚未改用 zShell（zShell 仓库的 `Z.Shell.Session` / `Z.ShellRunner`）；原因是 zShell 依赖其仓库内 vendored 的 zNetV2/lingofuse/zIPC 单元与运行库，本仓库为保证自包含克隆可编译，尚未引入这些依赖，也未建立随包 DLL 分发流程。
2. GUI 与 worker 之间、CLI/MCP 与 worker 之间当前通过 `progress.jsonl`、`worker.log`、`project.json` 文件交换进度与结果，尚未改为 LingoFuse 服务/事件通道。
3. 各组件（zASR/zTTS/翻译）当前以一次性 `--selftest` / CLI 子进程调用，尚未改为常驻 LingoFuse 服务。

上述三项在 `docs/verification.md` 与 `PLATFORM_COMPATIBILITY.md` 中同样标注为未完成边界，不作为已通过项对外宣称。后续整改方案：在仓库内以子模块或受控依赖目录固定 zShell 版本（含 `z_ipc_64.dll` 等运行库），把 GUI 的进程启动/停止迁移到 `TShellSession`，为 worker 增加 LingoFuse 服务端并按 `zub.ping/info/submit/status/cancel/result/shutdown` 暴露事件与结果。

## 3. LingoFuse 服务与接口规划（目标态，尚未实现）

- 服务名 `ZUB` / endpoint `ipc:zub`（或配置的 loopback 端口）；显式启动契约：`--role worker`、工作目录、数据目录、日志位置、超时与令牌。
- 接口：`zub.ping`、`zub.info`、`zub.list_voices`、`zub.submit`、`zub.status`、`zub.cancel`、`zub.retry`、`zub.get_result`、`zub.shutdown`。
- 主进程退出前终止全部子进程，无孤儿残留；异常退出可检测并降级或重启。

## 4. 流水线细节（A1 已验证）

```mermaid
flowchart LR
  IN["输入视频/音频"] --> EX["FFmpeg 抽 16 kHz 单声道 WAV"]
  EX --> ASR["zASR-WhisperCPP --selftest"]
  ASR --> MT["CTranslate2 + OPUS-MT（en→zh / zh→en）"]
  MT --> TTS["zTTS-Kokoro --selftest"]
  ASR --> SRT["segments → source.srt / target.srt"]
  TTS --> MUX["FFmpeg 封装 MP4：视频 + 配音 AAC + 软字幕"]
  SRT --> MUX
  MUX --> OUT["output.mp4 / dub.wav / project.json / summary.json"]
```

- `progress.jsonl` 事件：`stage`（stage/label/status/pct/duration_s/message）与 `done` / `failed`；GUI 与 CLI `status` 都读取该文件。
- 阶段耗时（18 秒公开片段）：probe 0.4 s、抽音频 0.2 s、ASR 约 17 s、翻译约 1.7 s、字幕约 0 s、配音约 8 s、封装 0.6 s，总计约 28.4 s（冷启动，随机器负载波动）。