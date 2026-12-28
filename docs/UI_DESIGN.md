# UI 设计 · Z-Dub Studio

> 状态：A2 已按本页落地（`.lfm + .pas` 成对，Lazarus/FPC LCL，设计器窗体 + 代码逻辑，零纯代码拼 UI）。
> 主题、字号与颜色语义来自 `DESIGN.md` 与 `91_LAZARUS_UI/LCL/standard-zstudio210.md`；实现后的实际控件、截图与验证结果以本页和 `verification.md` 为准。

## 1. 窗体清单

- 主窗口 `TZubMainForm`：`src/zub.mainform.lfm/.pas`，1280×820；任务队列 + 参数区 + 字幕时间轴 + 日志 + 底部操作栏。
- 设置窗口 `TZubSettingsForm`：`src/zub.settingsform.lfm/.pas`，820×664；组件路径 12 项、默认语言/音色/主题。
- 主题与配置单元：`src/zub.theme.pas`、`src/zub.appoptions.pas`、`src/zub.config.pas`；浅/深调色板、命令行选项、`settings.ini` 读写与演示遮罩。

主程序：`app/zdubstudio.lpr` + `app/zdubstudio.lpi`（含 DPI manifest，`UseXPManifest=True`）→ `bin/zdubstudio.exe`。
构建脚本：`scripts/build_gui.ps1`（pmmake 生成工程 → 补 manifest → lazbuild 编译）。

## 2. 主窗口布局（实际实现）

- **页头 `PnlHeader`（高 72）**：品牌块 `PnlBrandTile`（“ZD”）+ `LblBrand`（Z-Dub Studio，`Font.Height=-23`）+ `LblSubtitle`；右侧 6 个统一按钮：`BtnAdd` 添加视频、`BtnStart` 开始处理、`BtnStop` 停止、`BtnRetry` 重试、`BtnSettings` 设置、`BtnTheme` 浅色/深色。
- **参数条 `PnlParams`（高 68）**：`CbSrcLang`（自动检测/中文/英文）、`CbTgtLang`（中文/英文）、`CbVoice`（4 个音色项，默认第 3 号中文女声）、`EdOutRoot` 输出位置（仅显示工作目录相对路径）+ `BtnPickOut` 浏览、`LblComponents` 组件就绪状态（语音识别/翻译/配音，绿=就绪、橙=缺项）。
- **主体 `PnlBody`**：
  - 左侧 `PnlList`（宽 560）：`LblListTitle` 任务队列、`LblListHint` 引导、`GridTasks`（5 列：文件/阶段/进度/耗时/状态；`goRowSelect`，`OnPrepareCanvas` 按状态着色）。
  - 右侧 `PnlRight`（宽 672）：`LblPreviewTitle`（时间轴 · 文件名）、`LblPreviewMeta`（状态/方向/字幕数/耗时或错误提示）、`GridCues`（4 列：开始/结束/原文/译文）、`LblLogTitle` 处理日志、`MemoLog`（只读、可滚动）。
- **底栏 `PnlBottom`（高 56）**：`ProgressBar`（0–100）+ `LblStatus` 状态文字（正常灰蓝 / 成功绿 / 失败红 / 处理中强调色）+ `BtnExportSrt` 导出 SRT、`BtnOpenOutDir` 打开输出目录、`LblVersion`。
- **轮询**：非可视 `TmrPoll`（`TTimer`，400 ms）读取 worker 写出的 `progress.jsonl`，驱动进度、阶段、耗时和日志。

## 3. 设置窗口（实际实现）

- `Pnl` 内 12 条路径：`EdPath0..11` + `BtnPath0..11`（`Tag` 0..11，对应 FFmpeg、FFprobe、zASR 目录/数据根/解释器、zTTS 目录/数据根/解释器、仓库目录、工作进程解释器、CTranslate2 解释器、翻译脚本、输出根目录）。
- 默认参数：`CbDefSource`、`CbDefTarget`、`CbDefVoice`、`CbTheme`。
- 底部：`LblStatus`、`BtnReset` 恢复默认、`BtnCancel` 取消、`BtnSave` 保存并应用。
- `--demo-mask` 演示模式：路径以“…\末两段”遮罩显示，保存按钮禁用，状态栏提示“演示模式：本机路径已隐藏”。

## 4. 点击路径

1. 主窗点「添加视频」→ 选本地 mp4/mkv/mov/wav/mp3 → 左侧任务队列新增一行，状态“待处理”。
2. 在参数条选源语言（默认自动检测）、目标语言（默认中文）、音色（默认 3 号），必要时改输出位置。
3. 点「开始处理」→ 后台启动 `tools/zub_slice.py`，任务行与底部进度条实时显示阶段/进度/耗时；`MemoLog` 追加各阶段日志；可点「停止」终止整棵进程树。
4. 完成后任务状态变“已完成”，右侧加载字幕时间轴（原文/译文），「导出 SRT」「打开输出目录」启用；选中任务可回看历史作业。
5. 失败时任务行与状态栏红字显示“原因 + 下一步”，「重试」启用。
6. 点「设置」打开设置窗配置组件路径与默认参数，保存后写回 `bin/settings.ini`。

## 5. 四态与按钮启用规则

- **空态**：开始/停止/重试/导出 SRT/打开输出目录禁用；字幕区显示“添加视频并开始处理后，这里会显示原文与译文”。
- **处理中**：添加/开始禁用，停止启用；进度条与状态栏同步；字幕区显示当前阶段提示。
- **失败态**：进度归零，状态栏与预览区红色错误提示（只显示文件名，不泄露盘符），重试启用。
- **完成态**：进度 100%，状态栏绿色“已加载已完成任务：文件名（output.mp4）”，导出 SRT 启用。

## 6. 截图清单（5 张，已逐张过 P0）

1. `docs/screenshots/main_light.png`：主窗浅色，含 1 个已完成任务、完整字幕与日志。
2. `docs/screenshots/main_dark.png`：主窗深色，同一任务与日志。
3. `docs/screenshots/running_light.png`：真实运行中，语音识别 15%、停止可用、添加/开始禁用。
4. `docs/screenshots/error_state.png`：真实失败态，缺失输入文件，红字原因 + 下一步 + 重试可用。
5. `docs/screenshots/settings_dark.png`：设置窗深色，演示遮罩路径与保存禁用。

每张均只截单一工具窗口客户区，无桌面/任务栏/鼠标/盘符路径/机器名；`focus` 焦点虚线已通过 `ActiveControl := nil` 去除。
重截脚本：`scripts/capture_screenshots.ps1`（需 `ZUB_PMMAKE`、`ZUB_LAZBUILD` 及 `ZUB_DEMO_SAMPLES`、`ZUB_DEMO_JOB` 或参数）。

## 7. smoke 覆盖（20 项，全部通过）

`bin/zdubstudio.exe --smoke --smoke-out=<json>` 输出 `ok=true`，覆盖：
主窗体创建、任务表 5 列与表头、字幕表 4 列与表头、输出位置不显示盘符、组件状态文案、添加任务为待处理、主题切换翻转并恢复、设置窗主题/音色/源语言控件绑定、设置路径字段绑定、作业目录加载完成态任务、字幕解析 2 条、译文填充、导出 SRT 启用、任务日志合成 ≥3 行、FriendlyError 映射缺失输入与 ASR 失败中文提示。

## 8. 已知限制

- Win32 下深色主题的 `TMemo` 原生滚动条仍为浅色（LCL 属性限制），已在验证记录中如实注明。
- A2 字幕时间轴为只读展示（原文/译文/起止时间）；单元格内联微调与重排留待 A3 与 MCP/CLI 一起补。
- 组件路径依赖 `settings.ini`（不入库），首次使用由用户或安装包写入；未配置时顶栏显示缺项并给出中文提示。
## 9. 操作动图与 0.3.0 界面复核（2026-12-28）

- 新增 6 张真实操作 GIF 于 `docs/screenshots/anim/`：`anim_full_pipeline.gif`（真实 38 秒流程 5× 延时）、`anim_run_pipeline.gif`、`anim_params_select.gif`、`anim_theme_toggle.gif`、`anim_error_state.gif`、`anim_settings.gif`，均由 Z-Snap 2.5.0 从运行中的 `zdubstudio.exe` 客户区以 8 fps / 128 色 DXGI 录制。
- 录制踩坑：Z-Snap GIF 仅支持屏幕矩形（不支持窗口句柄），必须保证目标窗在最前；录制脚本增加 `CaptureGuard.cs` 在录制期间最小化与录制矩形重叠的非目标进程窗口并在结束后恢复，防止其他窗口（豆包/编辑器/桌面窗口）盖住客户区。LCL ComboBox 需点击右侧箭头区才能展开，LFM 子控件坐标须叠加父 Panel 偏移。
- 录完整流程时发现任务完成日志 `Format('已完成：%s（%.1fs）', [.., T.ElapsedText])` 把字符串传给 `%.1f` 浮点格式，完成后弹 LCL 异常框；改为 `Format('已完成：%s（%s）', ...)` 并把窗体版本标签统一为 `Z-Dub Studio 0.3.0` 后重编 GUI。真实 18 秒样例 32.5 秒完整跑通、无异常框，右下角显示 0.3.0。
- 5 张静态截图已用 0.3.0 重拍，与 6 张 GIF 一起通过目检：单一工具客户区、`--demo-mask`、无桌面/任务栏/鼠标/其他窗口/盘符路径；单 GIF 48–160 KB。