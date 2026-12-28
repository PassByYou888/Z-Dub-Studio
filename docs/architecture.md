# 架构设计 · Z-Dub Studio

本页按 `00_核心流程_Z系集成与APP主进程带子进程工艺.md` 定义进程拓扑与管控契约。A2/A3 落地“主进程带子进程”；A1 只验证底层纵向切片（Python 编排脚本顺序调用各组件）。

## 1. 目标架构（A2/A3 落地，VS Code 模式）

```mermaid
flowchart TB
  subgraph Main["主进程（唯一控制面，Lazarus/FPC LCL）"]
    UI["桌面 UI（.lfm + .pas）"]
    CLI["CLI 控制台工程"]
    MCP["MCP 门面（initialize / tools/list / tools/call / ping）"]
    CORE["主进程调度内核：任务队列(<=3)/日志/状态"]
  end

  subgraph Worker["Python 核心服务子进程（zub_core）"]
    ZUB["LingoFuse App ZUB / endpoint ipc:zub：pipeline / task / status / cancel / export"]
  end

  subgraph Backends["组件子进程（只由主进程经 zub_core 下发）"]
    ASR["zASR-WhisperCPP 服务（App ASR / ipc:asr）"]
    CT2["CTranslate2-LF 服务（App CT2 / ipc:ct2）"]
    TTS["zTTS-Kokoro 服务（App TTS / ipc:tts）"]
    FF["FFmpeg 媒体子进程（抽音频/封装）"]
  end

  UI --> CORE
  CLI --> CORE
  MCP --> CORE
  CORE -->|"zShell 启动/作业/结果/kill/回收"| ZUB
  CORE <-->|"LingoFuse 调用与事件"| ZUB
  ZUB -->|"LingoFuse"| ASR
  ZUB -->|"LingoFuse"| CT2
  ZUB -->|"LingoFuse"| TTS
  ZUB -->|"zShell 作业"| FF
```

- **主进程**：持有 UI / CLI / MCP 入口与全部子进程生命周期（启动 spawn、登记、心跳、超时、重启、终止 kill、回收、令牌下发、日志汇总）。唯一对外入口。
- **zub_core 子进程**：持有任务队列（最多 3 个任务）、流水线状态机、工程文件、调用 ASR / CT2 / TTS / FFmpeg 的编排；不直接面向用户；不私自再拉平行进程树（需要时按同一规则由主进程下发）。
- **组件服务**：沿用各组件既有的 LingoFuse App（ASR / CT2 / TTS）或在 A1 阶段使用的命令行入口（zASR-WhisperCPP / zTTS-Kokoro 的 `--selftest`、CTranslate2 本地翻译脚本、FFmpeg 子进程）。
- **进程间通信**：一律 LingoFuse；**主进程操控子进程**：一律 zShell（`zShell` 仓库的 `Z.Shell.Session` / `Z.Shell.LingoFuse` 单元或 `Z.ShellRunner.pas`）。禁止裸 `CreateProcess` / `ShellExecute` / `TProcess` 绕开；A1 阶段的 Python 编排脚本仅用于纵向切片验证，不作为最终多进程结构。

## 2. 启动契约（A2/A3 实现时遵守）

- zShell 启动 zub_core 时显式传入：`--role worker`、`--endpoint ipc:zub`（或配置的 loopback 端口）、工作目录、数据目录、令牌（环境变量下发，不落公开日志/仓库）、日志文件位置、资源与超时参数。
- 主进程启动时依次拉起组件服务（ASR / CT2 / TTS）或按其健康检查结果降级；主进程退出前必须终止全部子进程，不留孤儿进程（smoke 必测）。
- 默认只监听回环（127.0.0.1）或显式配置地址；令牌不写入仓库、文档与公开日志。
- 失败策略：子进程异常退出被主进程发现并按策略重启或标记任务失败；任务失败可重试；单任务失败不影响其它任务。

## 3. 服务与接口清单（目标）

- LingoFuse App `ZUB` / `ipc:zub`：
  - `zub.ping`、`zub.info`、`zub.list_voices`、`zub.submit`（输入文件、源语言、目标语言、音色、输出目录）、`zub.status`（任务 id / 阶段 / 进度 / 日志 / 错误）、`zub.cancel`、`zub.retry`、`zub.get_result`（MP4 / SRT / 工程 JSON 路径）、`zub.shutdown`。
- 复用组件 API：
  - ASR：`asr.transcribe`（zASR-WhisperCPP，返回 segments）。
  - CT2：`translate` / `translate_batch`（CTranslate2-LF，文本数组）。
  - TTS：`tts.synthesize`（zTTS-Kokoro，返回 WAV 路径与时长）。
- MCP 工具映射（A3）：`zub_submit_task`、`zub_get_task`、`zub_cancel_task`、`zub_list_voices`、`zub_get_result`，并支持 `initialize`、`tools/list`、`tools/call`、`ping`。

## 4. A1 纵向切片（已实现，不是最终多进程结构）

```mermaid
flowchart LR
  IN["输入视频（18 秒公开片段）"] --> EX["FFmpeg 抽 16 kHz 单声道 WAV"]
  EX --> ASR["zASR-WhisperCPP --selftest（App ASR）"]
  ASR --> MT["CTranslate2 + OPUS-MT（en→zh / zh→en）"]
  MT --> TTS["zTTS-Kokoro --selftest（App TTS）"]
  ASR --> SRT["segments → 原文 SRT / 译文 SRT"]
  TTS --> MUX["FFmpeg 封装 MP4：视频流 + 配音 AAC + 软字幕"]
  SRT --> MUX
  MUX --> OUT["输出：MP4 / SRT / 配音 WAV / 工程 JSON"]
```

- 脚本：`tools/zub_slice.py`（参数全部通过 CLI 或环境变量传入，仓库内不存盘符路径）。
- 状态机（任务）：`pending → extracting → transcribing → translating → synthesizing → subtitling → muxing → done | failed`；失败保留已完成阶段与日志，可重试。
- 工程 JSON（`project.json`）：输入路径、时长、源/目标语言、音色、各阶段起止时间与耗时、ASR 文本与 segments、翻译结果、TTS 结果、输出文件清单。

## 5. 数据与隐私

- 视频、音频、模型、输出都在本机；不上传任何素材到我们自己的服务器；不采集遥测。
- 仓库不存盘符路径、机器名、GPU/CPU 型号、账号、令牌；运行证据写相对路径或占位符。
- 输出目录由用户选择，默认在工作目录的 `outputs/<任务名>/`。

## 6. 验证边界（如实记录）

- Windows x64 已实测（A1）；Linux / macOS 未实测，写入 `PLATFORM_COMPATIBILITY.md`（A4 补齐）。
- A1 中 ASR 与 TTS 使用组件的 `--selftest` 进程内入口；A2/A3 改为常驻服务 + LingoFuse 调用（需重测并更新本页与 `verification.md`）。