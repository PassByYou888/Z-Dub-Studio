# Z-Dub Studio

**Local video translation and dubbing workbench for Windows (desktop + CLI + MCP).** Video in, dubbed MP4 with soft subtitles and SRT out: speech recognition, en/zh translation, TTS dubbing, subtitle generation and MP4 muxing all stay on your own machine.

- Chinese README: [README.md](README.md)
- Product: [docs/PRODUCT.md](docs/PRODUCT.md) · Architecture: [docs/architecture.md](docs/architecture.md)
- UI: [docs/UI_DESIGN.md](docs/UI_DESIGN.md) · CLI: [docs/CLI.md](docs/CLI.md) · MCP: [docs/MCP_API.md](docs/MCP_API.md)
- Verification: [docs/verification.md](docs/verification.md) · Compatibility: [PLATFORM_COMPATIBILITY.md](PLATFORM_COMPATIBILITY.md)

## Screenshots

| Main (light) | Main (dark) |
|---|---|
| ![main light](docs/screenshots/main_light.png) | ![main dark](docs/screenshots/main_dark.png) |
| Running | Error / retry |
| ![running](docs/screenshots/running_light.png) | ![error](docs/screenshots/error_state.png) |

Settings dialog (dark, demo-masked paths): ![settings](docs/screenshots/settings_dark.png)

### Animated walkthroughs (recorded with Z-Snap on v0.3.0)

All GIFs are captured live from the client area of the running `zdubstudio.exe` with `--demo-mask`: one tool window only, no desktop/taskbar/cursor/other windows or sensitive paths.

**Full pipeline (real 38 s run, 5× time-lapse)**: read video -> ASR -> translate -> subtitles -> TTS -> export MP4, with no exception dialog on completion.

![full pipeline](docs/screenshots/anim/anim_full_pipeline.gif)

**Start processing**: task state, progress and log advance.

![start processing](docs/screenshots/anim/anim_run_pipeline.gif)

**Parameter selectors**: source language / target language / voice dropdowns opened and changed.

![parameter selectors](docs/screenshots/anim/anim_params_select.gif)

**Theme toggle**: light ↔ dark with a completed job loaded.

![theme toggle](docs/screenshots/anim/anim_theme_toggle.gif)

**Failure and retry**: missing input -> error hint -> retry.

![failure and retry](docs/screenshots/anim/anim_error_state.gif)

**Settings dialog (dark + masked paths)**: theme and default target language.

![settings dialog](docs/screenshots/anim/anim_settings.gif)

> GIFs and static screenshots were recaptured from the `v0.3.0` build; the bottom-right version label is `Z-Dub Studio 0.3.0`. This round also fixed a completion-log `Format` argument-type bug that raised an LCL exception dialog after a job finished.

## Status

- A0 reuse audit and A1 real 18-second vertical slice: done (ASR -> translate -> TTS -> SRT -> MP4 in about 28 s).
- A2 Lazarus/FPC LCL desktop UI: done (`.lfm + .pas` pairs, light/dark themes, `--smoke` 20/20, pure-code UI = 0).
- A3 CLI, MCP stdio server, portable package and installer: done (real CLI and MCP end-to-end runs).
- A4 public release: in progress.

## Quick start (Windows)

1. Deploy components locally: FFmpeg/FFprobe, zASR-WhisperCPP with model/runtime data root, CTranslate2 translation environment (OPUS-MT en-zh / zh-en), zTTS-Kokoro with Kokoro-82M multilingual ONNX model.
2. Copy `config/settings.ini.example` to `bin/settings.ini` and fill local paths.
3. Check dependencies and run:

```powershell
python tools\zdub_cli.py deps
bin\zdubstudio.exe
python tools\zdub_cli.py run --input demo.mp4 --target-lang zh --voice 3 --outdir out\demo
python tools\zdub_cli.py mcp-config
```

## MCP

`tools/zdub_mcp.py` speaks stdio JSON-RPC 2.0 (`initialize`, `ping`, `tools/list`, `tools/call`) and exposes 5 tools: `zdub_server_info`, `zdub_detect_dependencies`, `zdub_translate_video`, `zdub_get_job_status`, `zdub_export_srt`. It works with Z-AgentHub and any standard MCP client. See [docs/MCP_API.md](docs/MCP_API.md).

## Build from source

- Requires Lazarus 4.8 / FPC 3.2.2 and pmmake (`ZUB_PMMAKE`, `ZUB_LAZBUILD` or PATH).
- `powershell -File scripts\build_gui.ps1` builds `bin\zdubstudio.exe`.
- `powershell -File scripts\package.ps1` builds the Windows x64 portable ZIP with SHA-256.
- `powershell -File installer\install.ps1 -SuiteRoot <suite-root>` installs into a Z-Series suite and registers in Z-UpdateCenter `data\installed.json`.

## License

Apache-2.0 for original code and documentation (see [LICENSE](LICENSE)). Third-party components and models are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).