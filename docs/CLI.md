# 命令行接口（CLI）· Z-Dub Studio

`tools/zdub_cli.py` 是 Z-Dub Studio 的命令行入口（Python 3.10+，仅标准库）。它与桌面 UI、MCP 服务共用同一份配置 `bin/settings.ini`（或 `--config=` / 环境变量 `ZDUB_CONFIG`）与同一条流水线 `tools/zub_slice.py`。

## 命令一览

- `deps [--json]`：检查 FFmpeg/FFprobe、语音识别、翻译、配音、编排脚本；缺失退出码 2。
- `run --input <文件> [--outdir <目录>] [--source-lang auto|en|zh] [--target-lang zh|en] [--voice 3|10|50|4] [--timeout 900] [--json]`：翻译配音一条视频或音频，产出 MP4、SRT 与工程文件。
- `status --job-dir <目录> [--json]`：读取作业状态、阶段、字幕与产物。
- `export-srt --job-dir <目录> [--output <文件或目录>] [--json]`：导出译文 SRT。
- `mcp-config [--json]`：打印标准 MCP 客户端配置片段（stdio）。
- `selftest`：离线自检 8 项（配置、依赖检测、参数校验、缺失目录处理）。

## 示例

```powershell
python tools\zdub_cli.py deps
python tools\zdub_cli.py run --input demo.mp4 --target-lang zh --voice 3 --outdir out\demo
python tools\zdub_cli.py status --job-dir out\demo
python tools\zdub_cli.py export-srt --job-dir out\demo --output out\demo\exported.srt
```

`run --json` 返回：`ok`、`job_dir`、`elapsed_s`、`exit_code`、`output_mp4`、`source_srt`、`target_srt`、`cue_count`、`cues`、`status`、`last_progress`、`summary`；失败时附带 `error`、`message`、`log_tail`。成功且产物齐全退出码 0，失败退出码 1。

## 配置解析顺序

1. `--config` 参数（主命令位置，例如 `python tools\zdub_cli.py --config .\my_settings.ini deps`）。
2. 环境变量 `ZDUB_CONFIG`。
3. 仓库或安装目录的 `bin/settings.ini`（`config/settings.ini.example` 为模板）。
4. 空值回退到环境变量 `ZUB_FFMPEG`、`ZUB_FFPROBE`、`ZUB_ASR_DIR`、`ZUB_ASR_PYTHON`、`ZUB_ASR_LAB_ROOT`、`ZUB_TTS_DIR`、`ZUB_TTS_PYTHON`、`ZUB_TTS_LAB_ROOT`、`ZUB_CT2_PYTHON`、`ZUB_CT2_TRANSLATE`、`ZUB_WORKER_PYTHON`、`ZUB_OUTPUT_ROOT`。

## 退出码

- 0：成功；`deps` 全部就绪；`selftest` 全通过。
- 1：`run`/`status`/`export-srt` 执行失败。
- 2：`deps` 发现缺失组件。

## 依赖前提

组件安装与路径填写见 `docs/PRODUCT.md` 与 `docs/REUSE_AUDIT.md`；运行前先执行 `deps` 确认全部 OK。CLI 不下载模型、不改系统环境，所有产物写入 `--outdir` 或配置的 `output_root`。