# Captures the five documentation screenshots from the built GUI.
# Run after scripts\build_gui.ps1. P0 rule: each capture is the client area of
# one Z-Dub Studio window only (no desktop, taskbar, cursor or machine paths).
param(
  [string]$SampleDir = $env:ZUB_DEMO_SAMPLES,
  [string]$JobDir = $env:ZUB_DEMO_JOB
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$exe = Join-Path $repo 'bin\zdubstudio.exe'
if (-not (Test-Path $exe)) { throw 'Build bin\zdubstudio.exe first (scripts\build_gui.ps1).' }
if (-not $SampleDir) {
  $SampleDir = if ($env:ZUB_DEMO_SAMPLES) { $env:ZUB_DEMO_SAMPLES } else { Join-Path $repo 'samples' }
}
if (-not $JobDir) {
  $JobDir = if ($env:ZUB_DEMO_JOB) { $env:ZUB_DEMO_JOB } else { Join-Path $repo 'Temp\demo_job' }
}
if (-not (Test-Path (Join-Path $SampleDir 'sintel_clip_18s.mp4'))) { throw 'Missing demo sample sintel_clip_18s.mp4; set ZUB_DEMO_SAMPLES.' }
if (-not (Test-Path (Join-Path $JobDir 'project.json'))) { throw 'Missing demo job dir with project.json; set ZUB_DEMO_JOB.' }

$shots = Join-Path $repo 'docs\screenshots'
New-Item -ItemType Directory -Force -Path $shots | Out-Null
$cap = Join-Path $PSScriptRoot 'capture_window.ps1'

& $cap -Exe $exe -Arguments "--theme=light --demo-mask --job-dir=$JobDir" -OutFile (Join-Path $shots 'main_light.png') -WindowClassLike 'Window' -WindowTitleLike '本地视频翻译配音工作台' -WaitMs 1600
& $cap -Exe $exe -Arguments "--theme=dark --demo-mask --job-dir=$JobDir" -OutFile (Join-Path $shots 'main_dark.png') -WindowClassLike 'Window' -WindowTitleLike '本地视频翻译配音工作台' -WaitMs 1600

# Real mid-run capture: the GUI starts a real worker on the 18 s sample clip.
& $cap -Exe $exe -Arguments "--theme=light --demo-mask --auto-input=$SampleDir\sintel_clip_18s.mp4 --auto-run" -OutFile (Join-Path $shots 'running_light.png') -WindowClassLike 'Window' -WindowTitleLike '本地视频翻译配音工作台' -WaitMs 6500

# Close the worker process tree left behind when the GUI window is closed.
Get-CimInstance Win32_Process | Where-Object {
  $_.CommandLine -and ($_.CommandLine -match 'zub_slice\.py|asr_lf_service\.py|tts_lf_service\.py|whisper-cli')
} | ForEach-Object {
  try { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch { }
}

# Real failure capture: input file deliberately missing.
& $cap -Exe $exe -Arguments "--theme=light --demo-mask --auto-input=$SampleDir\missing_clip.mp4 --auto-run" -OutFile (Join-Path $shots 'error_state.png') -WindowClassLike 'Window' -WindowTitleLike '本地视频翻译配音工作台' -WaitMs 2800

# Settings dialog in dark theme with paths masked.
& $cap -Exe $exe -Arguments "--theme=dark --demo-mask --open-settings" -OutFile (Join-Path $shots 'settings_dark.png') -WindowTitleLike '组件与默认参数' -WaitMs 1800

Get-ChildItem -LiteralPath $shots -Filter '*.png' | Select-Object Name, Length | Format-Table -AutoSize