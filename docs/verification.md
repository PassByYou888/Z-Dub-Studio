# 验证记录 · Z-Dub Studio（A0 / A1 / A2 / A3）

验证日期：2026-12-28。以下结果全部来自真实执行，不含 mock 或只看配置成功。
路径均以环境变量与占位符表示（`<repo>`、`<asr-root>`、`<tts-root>`、`<lab>`），不含本机盘符、机器名、账号或硬件型号。

## 1. A0 复用审计实测

- `zASR-WhisperCPP`：`asr_lf_service.py --info` 正常输出服务名/版本；配置模型 `whisper-large-v3-turbo-ggml`；按数据根约定准备 `<asr-root>/models/whisper-large-v3-turbo-ggml`、`<asr-root>/runtime/whispercpp`（目录联接复用已就绪模型/运行时）、`<asr-root>/envs/whispercpp`（新建 Python 3.14 标准库 venv）。
- `zTTS-Kokoro`：`tts_lf_service.py --engines` 返回 `python_ok=true`、`model_ok=true`、`default_voice=3`（Kokoro-82M v1.1 多语言 ONNX，CPU）。
- CTranslate2 离线运行时：`ctranslate2 4.9.4` / `sentencepiece 2.0.3` 可导入；`opus-mt-en-zh` 与 `opus-mt-zh-en` 模型目录完整（各 8 个文件）。
- FFmpeg / FFprobe：可执行，版本 9.0.2 full build shared。
- 发现：`zCaption-LF` 为图像描述（image caption）服务，非字幕组件；`zTranslate` 为代码国际化工具，非通用翻译服务；`CTranslate2-LF` 的 `ct2_lf_service.exe` 未在本机部署。

详见 [`REUSE_AUDIT.md`](REUSE_AUDIT.md)。

## 2. 测试素材准备（公开测试视频）

- 来源：Blender Foundation 开源电影《Sintel》官方预告片（Creative Commons Attribution 3.0，公开下载 URL：`https://media.w3.org/2010/05/sintel/trailer.mp4`）。
- 本地保留原始文件 `sintel_trailer.mp4`（52.208 s，854×480，H.264 + AAC 48 kHz 立体声），并裁出 18 秒片段 `sintel_clip_18s.mp4`（18.005 s）作为首版纵向切片的公开测试视频。视频文件不入 Git（`.gitignore` 排除）。
- 探测命令：`ffprobe -v error -show_entries format=duration,size,bit_rate:stream=index,codec_type,codec_name,width,height,sample_rate,channels -of default=noprint_wrappers=1 <file>`。

## 3. 组件级实测（A0 探测）

- **ASR 探测（18 s 片段冷启动）**：命令 `python -X utf8 asr_lf_service.py --selftest --audio <wav> --language auto`（`ASR_LAB_ROOT=<asr-root>`）。结果 `ok=true`，text=`What brings you to the land of the gatekeepers?`，language=`en`，confidence=0.9105，elapsed_s=21.062，rtf=1.1697，segments=1 条（0–18 s）；wall 22.17 s。
- **ASR 探测（52 s 预告片，热缓存）**：同上，`--language en`。结果 `ok=true`，2 个 segments（0–30、30–51.92），含两句对白；wall 18.44 s。
- **翻译探测（en→zh）**：命令 `ctranslate2-python translate.py --direction en-zh --text "What brings you to the land of the gatekeepers?"`。结果 `你怎么会到守门人的地方来呢?`；约 1–2 s（含模型加载）。
- **TTS 探测（中文）**：命令 `python -X utf8 tts_lf_service.py --selftest --engine kokoro --text "你怎么会到守门人的地方来呢？"`（`TTS_LAB_ROOT=<tts-root>`）。结果 `ok=true`，sample_rate=24000，duration_s=2.739，synth_s=1.054，rtf=0.385，voice=3，file_bytes=131492；wall 18.66 s（含首次模型加载）。

## 4. A1 纵向切片（端到端，已通过）

一条命令串联（`tools/zub_slice.py`），环境变量指定本机路径（示例）：

```
set ZUB_FFMPEG=<ffmpeg.exe>
set ZUB_FFPROBE=<ffprobe.exe>
set ZUB_ASR_DIR=<zASR-WhisperCPP repo>
set ZUB_ASR_PYTHON=<python>
set ZUB_ASR_LAB_ROOT=<asr data root>
set ZUB_TTS_DIR=<zTTS-Kokoro repo>
set ZUB_TTS_PYTHON=<python>
set ZUB_TTS_LAB_ROOT=<tts data root>
set ZUB_CT2_PYTHON=<ctranslate2 venv python>
set ZUB_CT2_TRANSLATE=<translate.py>
python tools/zub_slice.py --input <sintel_clip_18s.mp4> --outdir <job dir> --source-lang auto --target-lang zh
```

真实结果（`source-data/a1_slice/summary.json`）：

- 输入：`sintel_clip_18s.mp4`（854×480，H.264 + AAC 48 kHz 立体声，18.005 s，1,576,518 字节）。
- 状态：`done`，`errors=[]`，总耗时 28.428 s。
- 各步骤耗时：probe_input 0.451 s；extract_audio 0.201 s；transcribe 17.299 s（elapsed_s=16.409，rtf=0.9114，language=en，confidence=0.9105，1 个 segment）；translate 1.692 s（direction=en-zh，1 条）；subtitles 0.001 s（1 条）；synthesize 8.161 s（synth_s=0.922，rtf=0.336，duration_s=2.741，sample_rate=24000，voice=3）；export_mp4 0.623 s（1,313,966 字节）。
- 识别文本：`What brings you to the land of the gatekeepers?`
- 译文：`你怎么会到守门人的地方来呢?`
- 输出文件（作业目录）：`output.mp4`、`dub.wav`、`source.srt`、`target.srt`、`project.json`、`asr.json`、`translation.json`、`tts.json`；脱敏证据存放在 `source-data/a1_slice/`。
- `ffprobe` 复核 `output.mp4`：duration=18.000 s；stream 0 video h264 854×480；stream 1 audio aac 24000 Hz 单声道（language=chi）；stream 2 subtitle mov_text（language=chi）；size=1,313,966 字节。
- 双向翻译验证：`translate.py --direction en-zh --text "Local video translation keeps your files on your own computer."` → `本地视频翻译将您的文件保存在您自己的电脑上...`；`--direction zh-en --text "你怎么会到守门人的地方来呢？"` 返回英文（zh→en 模型可用，短句译文偏直译，后续可用更大的 OPUS-MT/NLLB 模型替换）。
- 测试素材与输出不入 Git；Demo 交付目录保留 `output.mp4` 等成片文件。

## 5. 失败点与已知边界

1. **`zCaption-LF` 不匹配**：方案原写“字幕复用 zCaption-LF 或现有字幕组件”，审计确认 zCaption-LF 是图像描述模型，不能生成字幕；已改为 ASR segments 生成 SRT（A2 在 UI 内做时间轴微调）。
2. **`zTranslate` 不匹配**：它是代码国际化工具，不接入视频字幕翻译。
3. **CTranslate2-LF 服务端未部署**：A1 用同底层 CTranslate2 Python 运行时 + 同一套 OPUS-MT 模型；A3 前需按 `REUSE_AUDIT.md` 第 6 节拍板集成方式。
4. **ASR 冷启动耗时偏高**：18 秒片段首次运行 RTV 1.17（wall 22.17 s），热缓存后 52 秒片段 wall 18.44 s（rtf≈0.35）；A2/A3 以常驻服务复用模型。
5. **segment 时间戳偏粗**：whisper.cpp 默认按 30 秒窗口返回段（18 秒片段返回 0–18 单段；52 秒返回两段）；A2 需要细化字幕时间轴（逐句切分 + UI 微调）。
6. **TTS `wall_ms` 含模型加载**：纯合成 `synth_s=1.054` 秒，首次 `wall_ms≈18.7` 秒；A2/A3 以常驻服务复用。
7. **FFmpeg 不在 PATH**：需通过环境变量 `ZUB_FFMPEG` / `ZUB_FFPROBE` 指定完整构建；安装包阶段（A3）随包携带或检测提示。

## 6. A2 桌面 UI 验证（已通过）

- 构建：`scripts/build_gui.ps1` 调用 pmmake 生成 `app/zdubstudio.lpi`，补 `UseXPManifest=True` + DPI manifest 后由 lazbuild 全量编译，输出 `bin/zdubstudio.exe`，`BUILD OK`。
- smoke：`zdubstudio.exe --smoke --smoke-out=<json>` 真实退出码 0，`ok=true`，20 项检查全通过（主窗、任务表 5 列、字幕表 4 列、输出位置脱敏、组件就绪文案、添加待处理、主题翻转恢复、设置窗控件与路径绑定、完成态作业加载、字幕解析与译文显示、导出 SRT 启用、日志合成、错误中文映射）。
- 真实运行：`--auto-input=<18 s 样本> --auto-run` 在 GUI 中启动真实 worker，截图时处于语音识别 15%、耗时 6.4 s，日志显示读取/抽取/识别开始，停止按钮启用、添加/开始禁用。
- 真实失败：`--auto-input=<不存在的文件> --auto-run` 约 0.7 s 进入失败态，状态栏与预览区红字提示“输入文件不存在，请确认文件未被移动或删除；然后点「重试」。”，重试启用。
- 截图：`docs/screenshots/` 5 张（主窗浅/深、运行中、失败态、设置深色）逐张目检通过 P0：单一窗体客户区、无桌面/任务栏/鼠标、无盘符路径/机器名、无焦点虚线框（`ActiveControl := nil`）。
- A2 阶段已知限制：Win32 深色主题下 `TMemo` 滚动条仍为原生浅色；字幕时间轴当前只读，内联微调留待 A3。

## 7. A3 CLI / MCP / 打包验证（已通过）

- 依赖检测：`python tools/zdub_cli.py deps` 全部 13 项 OK（FFmpeg/FFprobe、ASR 服务目录/解释器/数据根、配音服务目录/解释器/数据根、翻译解释器/脚本/模型、工作进程解释器、编排脚本），退出码 0；`selftest` 8/8 通过。
- CLI 真实运行：`python tools/zdub_cli.py run --input <18 s 片段> --outdir <作业目录> --target-lang zh --voice 3 --json` 退出码 0，`ok=true`，耗时 28.665 s，1 条字幕；`status` 返回 `done` 及 7 个阶段（probe_input/extract_audio/transcribe/translate/subtitles/synthesize/export_mp4）；`export-srt` 导出 73 字节 SRT；`ffprobe` 复核 `output.mp4` 为 18.000 s、H.264 + AAC + mov_text。
- MCP 协议测试：`python tests/mcp_e2e.py` 11/11 通过——`initialize` 返回协议版本与 serverInfo、`notifications/initialized`、`ping`、`tools/list` 5 个工具、`zdub_server_info`、`zdub_detect_dependencies` 全就绪、非法参数 `isError=true`、未知方法 `-32601`、缺失作业目录与缺失 SRT 的 `isError=true`。
- MCP 真实端到端：`python tests/mcp_e2e.py --real-run --sample <18 s 片段>` 19/19 通过——`zdub_translate_video` 返回 `ok=true`，`output.mp4`、`target.srt` 均存在且字幕 ≥1 条，`zdub_get_job_status` 返回 `done` 且产物齐全，`zdub_export_srt` 写出 `exported.srt` 且字节数 >0。
- 便携包：`scripts/package.ps1` 生成 `release/dist/Z-Dub-Studio-0.3.0-win64.zip`，45 个文件，1,423,818 字节，SHA-256 `a4b24a00fff14602ca8642f3a42725157d730a1142138e6c934de5290ae50012`；包内无本机配置与临时文件。
- 安装与登记：解压到临时套件根运行 `installer/install.ps1 -SuiteRoot <套件根>` 退出码 0，安装到 `tools\z-dub-studio\`，`data\installed.json` 写入 `id=z-dub-studio / version=0.3.0 / install_dir=tools\z-dub-studio / channel=stable`；安装后的 `tools\zdub_cli.py deps` 以配置运行全部就绪。
- Z-UpdateCenter：已用 `tools/publish_entry.ps1` 写入 `index\tools\z-dub-studio.json`（0.3.0，1,423,818 字节，sha256 与包体一致，Windows-x64 ZIP，GitHub 主地址 + Gitee 镜像）；总索引重建与 URL 验证待 A4 上传 Release 后执行。

## 8. 尚未完成与后续阶段

- 多进程结构整改：当前 GUI 用 LCL `TProcess`、CLI/MCP 用 Python `subprocess` 启动 worker，进度经 `progress.jsonl`/日志文件交换；尚未按刚性工艺改用 zShell（`Z.Shell.Session`/`Z.ShellRunner`）与 LingoFuse 通信，见 `docs/architecture.md` 第 2 节。
- A4：双平台 Release 上传制品、`build_index.ps1` + `verify_index.ps1`、GitHub / Gitee 推送与回读、zpascal.net 透明推送与公网回读、WorkLog 与 `00_INDEX.md` 回写。
- 字幕时间轴单元格内联微调；ASR/TTS 由一次性 `--selftest` 子进程改为常驻服务；CTranslate2-LF 服务端三选一集成方式。
- A4 GitHub / Gitee 双推与回读、zpascal.net 透明推送与公网回读、WorkLog 与 `00_INDEX.md` 回写。
- Linux / macOS 编译与运行（写入 PLATFORM_COMPATIBILITY.md）。
## 9. 0.3.0 动图与完成态修复复验（2026-12-28）

- 完成态修复：`src/zub.mainform.pas` 任务完成日志由 `Format('已完成：%s（%.1fs）', [T.OutputMp4, T.ElapsedText])` 改为 `Format('已完成：%s（%s）', [T.OutputMp4, T.ElapsedText])`，消除字符串传入浮点格式符导致的 LCL 异常框；`src/zub.mainform.lfm` 版本标签由 `0.2.0` 统一为 `0.3.0`，重编 `bin\zdubstudio.exe`。
- 真实复验：18 秒公开样例完整跑通（32.5 秒），日志显示 `已完成：output.mp4（32.5s）`，无异常框；5 张静态图与 6 张 Z-Snap 动图均由 0.3.0 二进制录制并目检通过（单 GIF 48–160 KB，低于 4 MB 限制）。