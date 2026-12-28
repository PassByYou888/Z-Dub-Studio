# 产品定义与规格 · Z-Dub Studio

## 一句话定义

Z-Dub Studio 是本地视频翻译配音工作台：在一台 Windows 台式/笔记本上完成「视频 → 语音识别 → 翻译 → 配音 → 字幕 → 导出成片」的完整流程，不上传视频到第三方网站，并同时提供 CLI 与标准 MCP API 供自动化调度。

## 目标用户与真实问题

- **自媒体 / 跨境卖家**：把中文视频转英文配音，或把英文视频转中文字幕 + 中文配音。
- **教师 / 学生**：给课程视频生成字幕与配音版本。
- **普通用户**：本地处理，不把视频上传到第三方网站。
- **开发者 / 智能体用户**：复用 CLI 或 MCP 能力，把视频翻译配音作为一条本地流水线组件。
- **真实问题**：现有在线视频翻译产品需要上传素材、按分钟计费、结果不可控；本地命令行工具分散（识别、翻译、合成、封装各一套），普通人无法一次装好跑通。
- **现有替代**：在线视频翻译网站、剪映/剪辑软件字幕流程、零散的 Python 脚本。
- **差异价值**：一仓库、一主界面、一安装包；本地离线权重；Z 系已有 ASR / 翻译 / TTS / 媒体组件直接组合，不重写底层；桌面 UI 与 CLI / MCP 共用同一核心服务。

## 长期有用在哪里

- 搜索词长期存在：视频翻译、视频配音、离线视频翻译、字幕翻译、视频转英文、视频转中文、本地配音、批量字幕翻译；英文：local video translator、video translation and dubbing、offline dubbing、subtitle translation、srt translate、video translator for Windows。
- 装上就能解决一个具体问题：一条视频进去，带配音和字幕的 MP4 与 SRT 出来。
- 不是一次性 Demo：代码按阶段可继续加小功能（更多音色、DOCX/更多语言等都有明确扩展点）。
- 作为 Z 系项目群的应用拼图，与 zASR、CTranslate2-LF、zTTS、Z-Shotcut-LF、Z-MediaStudio 互相引用、互相带动。

## 首版必须做（MVP）

- 导入常见视频/音频文件（mp4 / mkv / mov / wav / mp3 / m4a 等，经 FFmpeg 解复用）。
- 语音识别：复用 zASR 系列中最稳的 1 个后端（A0 审计选定 zASR-WhisperCPP：Whisper large-v3-turbo GGML，本地 CPU）。
- 翻译：中英互译优先（en→zh / zh→en），复用 CTranslate2 + OPUS-MT 本地模型（以 CTranslate2-LF 的服务协议为接入目标）。
- 配音：复用 zTTS 系列 1–2 个稳定后端（A0 审计选定 zTTS-Kokoro：Kokoro-82M 多语言 ONNX，CPU，24 kHz）。
- 字幕：由 ASR 时间段生成 SRT，支持时间轴查看与简单微调。
- 导出：MP4（带配音/字幕）、SRT、工程文件（JSON）。
- 任务队列：先支持最多 3 个任务，失败可重试。
- 明确显示每一步进度、日志、错误、输出目录。
- 提供 CLI 和标准 MCP API（`initialize`、`tools/list`、`tools/call`、`ping`），可被 Z-AgentHub 或其他 MCP 客户端调用。
- 安装包可直接运行，接入 Z-UpdateCenter（A3）。

## 首版明确不做

- 不做口型同步。
- 不做直播实时翻译。
- 不做 20 种语言。
- 不接 20 个 TTS 引擎。
- 不做复杂视频剪辑器。
- 不做移动端首发。
- 不做 8 套主题、几十张 Demo 截图、重复后端仓库。
- 不为“看起来大”加空壳页面。

## 用户角色与主任务路径（A2 桌面端）

- **普通用户（3 步内）**：① 添加视频 → ② 选择目标语言与配音音色 → ③ 开始并导出。中间在任务列表查看进度、取消、重试，在日志区查看每一步结果，在字幕区查看时间轴并做简单微调。
- **开发者 / 智能体**：通过 MCP 工具调用提交任务、查询任务状态、取回输出；或 CLI 一条命令传入输入文件、目标语言、音色、输出目录。

## 成功指标

- A1：一条真实公开视频完整跑通并导出可播放 MP4 + SRT（已完成，见 `docs/verification.md`）。
- A2：普通用户 10 分钟内完成一条视频翻译配音并导出；`audit_repo.py` 纯代码 UI = 0；真实浅/深主题截图逐张通过 P0 红线。
- A3：CLI / MCP 真实可用，主进程带子进程无孤儿进程，Windows 安装包可安装可运行，`--smoke` 通过，Z-UpdateCenter 登记。
- A4：README 能让陌生人照步骤跑通；真实截图 ≤ 5 张核心图；一仓库、一主界面、一安装包。

## 关键假设与边界

- 本地 CPU 可用即可跑通（Whisper GGML CPU + Kokoro ONNX CPU + CTranslate2 int8 CPU）；GPU 加速不是首版前置条件，只作为后续可选项。
- 中英互译优先；其他语言不做承诺。
- 翻译模型为 OPUS-MT en-zh（Apache-2.0）/ zh-en（CC-BY-4.0），质量以中英短句/字幕为主；首版不做术语表与人工译后编辑。
- 配音按整段合成后再封装到原视频时长；逐句对齐与语速微调属于 A2 及之后的体验增强，不做口型同步。

## 依赖清单（首版）

- FFmpeg 9.0.2 full build（ffmpeg / ffprobe）用于抽音频、封装 MP4/SRT。
- zASR-WhisperCPP 服务与 Whisper large-v3-turbo GGML 模型（数据根由 `ASR_LAB_ROOT` 指定）。
- CTranslate2 运行时（4.9.4）+ OPUS-MT en-zh / zh-en 模型（以 CTranslate2-LF 服务为集成目标）。
- zTTS-Kokoro 服务与 Kokoro-82M v1.1 多语言 ONNX 模型（数据根由 `TTS_LAB_ROOT` 指定）。
- Python 3.10+ 控制进程（A1 切片用 Python 3.14 标准库 + 各组件自带依赖）。

详细审计事实见 [`REUSE_AUDIT.md`](REUSE_AUDIT.md)。