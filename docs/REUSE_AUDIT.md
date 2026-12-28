# A0 复用审计 · Z-Dub Studio

审计日期：2026-12-28。审计范围：附件方案中列出的全部候选组件（zASR、翻译、zTTS、zCaption-LF、媒体处理、进程通信）。
本页只记录可复核的事实与结论，不含本机盘符、机器名、账号或硬件型号；具体命令统一写为环境变量占位。

## 1. 结论摘要

- **选定最小可执行链路**：`视频/音频 → FFmpeg 抽 16 kHz 单声道 WAV → zASR-WhisperCPP（Whisper large-v3-turbo GGML，CPU）→ CTranslate2 + OPUS-MT（en→zh / zh→en）→ zTTS-Kokoro（Kokoro-82M ONNX，CPU）→ SRT 字幕 → FFmpeg 封装 MP4（配音音轨 + 软字幕）`。
- **选定 ASR 后端**：zASR-WhisperCPP（1 个后端）。理由：CPU 即可跑、对中英都稳定、返回带 `start/end/text` 的 `segments` 可直接生成 SRT；A0/A1 已实测跑通。
- **选定 TTS 后端**：zTTS-Kokoro（1 个引擎，103 个说话人，中文默认 voice 3）。理由：CPU、依赖轻（sherpa-onnx）、模型与运行环境已在本机数据根就绪，实测中文合成可用。
- **选定翻译**：CTranslate2 + OPUS-MT（与 CTranslate2-LF 是同一底层与同一套模型）。**缺口**：CTranslate2-LF 的 `ct2_lf_service.exe` 服务端尚未在本机部署，A1 用同底层 CTranslate2 Python 运行时 + 同一份 opus-mt 模型跑通；A3 前需决策集成方式（见第 6 节）。
- **修正两处方案复用建议（审计发现）**：
  1. `zCaption-LF` 是**图像描述（image caption）**服务（BLIP / Florence-2 / OFA-CN / mPLUG 等视觉模型），不是视频字幕/时间轴组件；不能用来生成 SRT。字幕改为由 ASR 的 `segments` 时间戳生成 SRT。
  2. `zTranslate` 是 Delphi/Lazarus **代码国际化（.lfm/.pas/.dfm 文本翻译）** 工具，不是通用机器翻译服务；不能作为视频字幕翻译后端。

## 2. 逐组件审计

### 2.1 zASR-WhisperCPP（采用）

- 仓库与服务入口：`asr_lf_service.py`；LingoFuse App `ASR`，端点 `ipc:asr`。
- API：`asr.info`、`asr.health`、`asr.list_models`、`asr.list_languages`、`asr.transcribe`、`asr.ping`、`asr.bye`、`asr.shutdown`。
- 默认模型：`whisper-large-v3-turbo-ggml`，模型文件 `ggml-model.bin`（1,624,555,275 字节），运行时 `whisper-cli.exe` + 4 个 DLL（whisper / ggml / ggml-base / ggml-cpu），CPU f16、16 线程。
- 数据根（`ASR_LAB_ROOT`）约定：`models/whisper-large-v3-turbo-ggml/`、`runtime/whispercpp/`、`envs/whispercpp/Scripts/python.exe`（控制进程只需标准库）。
- 输入：wav / mp3 / flac / m4a / ogg / opus / aac / wma / webm（mp4 需先经 FFmpeg 抽音轨为 wav）。
- 输出：`text`、`language`、`confidence`、`elapsed_s`、`rtf`、`segments[]`（`start` / `end` 秒、`text`、`raw_text`），无逐词时间戳。
- 本机实测状态：模型与 whisper-cli 已存在，通过目录联接复用；新建标准库 venv 后 `--selftest` 通过（见 `verification.md`）。
- 已知边界：长音频建议调用方分段；段级时间戳较粗（整段 18 秒音频返回 0–18 一个 segment），字幕时间轴细化记入 A2 待办。

### 2.2 zASR 系列的其它后端（未采用，记录备选）

- `zASR-SenseVoice`：SenseVoiceSmall（FunASR/PyTorch，CPU/CUDA 都验证过），多语言 + ITN + 情感/事件标签；模型 937 MB；需 FunASR venv。
- `zASR-Whisper`：faster-whisper large-v3-turbo（PyTorch）；CPU 上此前实测 RTF 约 3.76，较慢。
- `zASR-Qwen3-ASR`：需 GPU，此前 RTF 约 0.52；首版不作为 CPU 默认。
- `zASR-sherpa-onnx`：SenseVoice int8 ONNX，CPU 此前实测 RTF 约 0.35，启动轻；作为后续可选第二后端，不在首版接入。
- `zASR-FireRedASR2`、`zASR-vosk-api`：存在，不选。

### 2.3 翻译（CTranslate2-LF / OPUS-MT，部分采用）

- `CTranslate2-LF`：C++ 服务 `ct2_lf_service.exe`（LingoFuse App `CT2`，端点 `ipc:ct2`，6 个 API：`translate`、`translate_batch`、`list_models`、`info`、`tokenize`、`shutdown`），CPU / GPU 两个变体；模型 `opus-mt-en-zh`（Apache-2.0）与 `opus-mt-zh-en`（CC-BY-4.0），来自 ModelScope `PassByYou888/ctranslate2-lf-models`，目录 `<models_root>/opus-mt-en-zh/`、`<models_root>/opus-mt-zh-en/`。
- 本机状态：未见已部署的 `ct2_lf_service.exe`（仓库内无 `deploy/cpu`，Release 未下载）；但 CTranslate2 4.9.4 + sentencepiece 2.0.3 的离线 Python 运行时与同一套 opus-mt 模型（各 8 个文件，`model.bin` 约 148 MB）可用。
- A1 采用：同一 CTranslate2 底层 + 同一 OPUS-MT 模型，通过本地翻译脚本调用；实测 en→zh 可用。
- A3 集成选项（待老张拍板，见第 6 节）：
  1. 下载 CTranslate2-LF v0.3.0 Release 的 CPU 变体，按 App `CT2` / `ipc:ct2` 协议接入（最贴合复用关系）；
  2. 在本工具核心服务内置 ctranslate2 直调同一套模型（少一个服务进程，但绕过 CTranslate2-LF 服务层）；
  3. 自编译 CTranslate2-LF CPU 变体（需要 MSVC 构建环境，耗时）。

### 2.4 zTTS-Kokoro（采用）

- 服务入口：`tts_lf_service.py`；LingoFuse App `TTS`，端点 `ipc:tts`。
- 引擎：`kokoro`，Kokoro-82M v1.1 多语言（sherpa-onnx ONNX，CPU，24 kHz，103 个说话人，默认 `voice=3`，支持 zh / en / ja）。
- 数据根（`TTS_LAB_ROOT`）约定：`envs/sherpa/Scripts/python.exe`、`models/kokoro/kokoro-multi-lang-v1_1/`（model.onnx / voices.bin / tokens.txt 等）。
- 本机实测状态：`--engines` 返回 `python_ok=true`、`model_ok=true`；`--selftest` 中文合成成功。
- 输出：`audio_path`（24 kHz 单声道 WAV）、`duration_s`、`synth_s`、`rtf`、`wall_ms`。
- 已知边界：`wall_ms` 包含首次模型加载（约 18 秒），`synth_s` 才是纯合成时间（2.74 秒文本合成为 1.05 秒）；A2/A3 应以常驻服务方式复用模型加载。
- 备选：`zTTS-CosyVoice2`（更自然，模型与依赖更重，需 GPU 更佳）、`zTTS-MeloTTS`（CPU 中文）；首版不接第二个引擎。

### 2.5 zCaption-LF（不采用，功能不匹配）

- 实际能力：图像字幕/图像描述（BLIP-base/large、Florence-2-base/large、OFA-CN、mPLUG 等视觉模型），LingoFuse App `Caption`，端点 `ipc:caption`，输入是图片。
- 结论：与视频字幕、SRT 时间轴无关；方案中“字幕复用 zCaption-LF”是误写，改用 ASR segments 生成 SRT，A2 在 UI 中做时间轴查看与简单微调。

### 2.6 zTranslate（不采用）

- 实际能力：Delphi/Lazarus/C 源码与窗体文本的自动国际化（.dfm/.fmx/.lfm/.pas 等），依赖 zDB 与可选百度翻译接口。
- 结论：不是通用机器翻译服务，不用于视频字幕翻译。

### 2.7 媒体处理与导出

- FFmpeg：9.0.2 full build shared（avcodec-63 / avformat-63 / avfilter-12 等 + ffmpeg.exe / ffprobe.exe）可用；本机仅不在 PATH，通过环境变量指定目录。用途：抽 16 kHz 单声道 WAV、裁剪/探测时长、封装 MP4（H.264 视频流拷贝 + AAC 配音 + mov_text 软字幕）。
- `Z-Shotcut-LF` / `Z-MediaStudio`：存在，首版不接入（不做剪辑器；导出由 FFmpeg 完成）；后续可作为“打开成片继续编辑”的扩展。
- `zShell` / `LingoFuse`：`zShell` 仓库与 `Z.ShellRunner.pas` 存在，LingoFuse 存在；A2/A3 主进程（Lazarus LCL）通过 zShell 启动/管控 Python 子进程，LingoFuse 跑父子通信。

### 2.8 共用运行环境检查（A0 实测）

- Python 3.14.7（控制进程）：`lingofuse` 可导入；用于 zASR / zTTS 服务的控制进程。
- sherpa-onnx venv：Python 3.11.18，`sherpa_onnx 2.0.4` 可导入（Kokoro worker 用）。
- CTranslate2 venv：Python 3.14，`ctranslate2 4.9.4`、`sentencepiece 2.0.3` 可导入（翻译用）。
- FFmpeg / FFprobe：可执行，版本输出正常。

## 3. 首版数据流（A1 实测链路）

1. 输入视频（公开测试片段，18.005 秒）→ FFmpeg 抽 16 kHz 单声道 WAV。
2. zASR-WhisperCPP `--selftest --audio <wav> --language auto`（等价的 LingoFuse `asr.transcribe` 调用）。
3. 对每个 segment 文本调用 CTranslate2 OPUS-MT（自动判定 en→zh 或 zh→en）。
4. 合并译文文本交给 zTTS-Kokoro `--selftest --engine kokoro --text <译文>`，得到配音 WAV。
5. 用 segments 起止时间生成原文 SRT 与译文 SRT。
6. FFmpeg 封装：原视频流 + 译文配音（AAC）+ 译文 SRT（mov_text 软字幕）→ MP4；同时输出工程 JSON（参数、各步骤耗时、输出文件清单）。

## 4. 缺口与待拍板

- [ ] **CTranslate2-LF 服务端部署方式**（三选一，见 2.3）。
- [ ] 字幕时间轴细化方案（A2）：使用 whisper token 时间戳重切句，或按标点/时长比例切分后允许用户在 UI 微调。
- [ ] A2 字形与主题：按 `91_LAZARUS_UI/LCL/standard-zstudio210.md` 的 2.15 Flux Workbench 口径实现，是否需要自定义渲染主壳由 A2 评估。
- [ ] 是否接入 `Z-Shotcut-LF` 作为成片后的高级编辑入口（首版不做）。

## 5. 门禁判定

- 最小可执行链路已明确并实测通过：**PASS**（A1 结果见 `verification.md`）。
- 关键依赖缺口仅 1 项（CTranslate2-LF 服务 exe 部署），已有可运行的等价替代（同一 CTranslate2 底层 + 同一 OPUS-MT 模型），不阻塞 A1；A3 前必须拍板。