# Build the portable Windows x64 release package for Z-Dub Studio.
# Output: release/dist/Z-Dub-Studio-<version>-win64.zip
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$version = '0.3.0'
$stageRoot = Join-Path $env:TEMP ('Z-Dub-Studio-stage')
$stage = Join-Path $stageRoot ('Z-Dub-Studio-' + $version + '-win64')
$dist = Join-Path $repo 'release\dist'
$zip = Join-Path $dist ('Z-Dub-Studio-' + $version + '-win64.zip')
if (Test-Path -LiteralPath $stage) { Remove-Item -Recurse -Force -LiteralPath $stage }
New-Item -ItemType Directory -Force -Path $stage, $dist, (Join-Path $stage 'bin') | Out-Null

$gui = Join-Path $repo 'bin\zdubstudio.exe'
if (-not (Test-Path -LiteralPath $gui)) { throw 'Missing bin\zdubstudio.exe (run scripts\build_gui.ps1 first).' }
Copy-Item -LiteralPath $gui -Destination (Join-Path $stage 'bin\zdubstudio.exe') -Force

foreach ($dir in @('tools','installer','docs','src','scripts','app','config','tests')) {
  $src = Join-Path $repo $dir
  if (-not (Test-Path -LiteralPath $src)) { continue }
  Copy-Item -LiteralPath $src -Destination (Join-Path $stage $dir) -Recurse -Force
}
foreach ($f in @('README.md','README_en.md','LICENSE','CHANGELOG.md','PLATFORM_COMPATIBILITY.md','THIRD_PARTY_NOTICES.md','llms.txt','pmmake.pms','.gitignore')) {
  $src = Join-Path $repo $f
  if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $stage $f) -Force }
}
# Drop build residue, local config and private logs from the package.
Get-ChildItem -LiteralPath $stage -Recurse -Directory | Where-Object { $_.Name -eq 'Temp' -or $_.Name -eq '__pycache__' } | Remove-Item -Recurse -Force
Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object {
  $_.Extension -in @('.log','.o','.ppu','.compiled','.lps','.res','.exe')
} | Where-Object { $_.FullName -ne (Join-Path $stage 'bin\zdubstudio.exe') } | Remove-Item -Force
foreach ($bad in @('bin\settings.ini','bin\settings.local.ini')) {
  $p = Join-Path $stage $bad
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
}
$files = @(Get-ChildItem -LiteralPath $stage -Recurse -File)
if ($files.Count -lt 30) { throw ("Staging looks incomplete: only " + $files.Count + " files") }
foreach ($rel in @('bin\zdubstudio.exe','tools\zub_slice.py','tools\zdub_core.py','tools\zdub_cli.py','tools\zdub_mcp.py','installer\install.ps1','config\settings.ini.example','docs\MCP_API.md','docs\CLI.md')) {
  if (-not (Test-Path -LiteralPath (Join-Path $stage $rel))) { throw "Staged file missing: $rel" }
}
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path $stage -DestinationPath $zip -CompressionLevel Optimal
$item = Get-Item -LiteralPath $zip
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
Set-Content -LiteralPath ($zip + '.sha256') -Value ($hash + '  ' + (Split-Path -Leaf $zip)) -Encoding ASCII
Write-Host ("ZIP: {0}" -f $zip)
Write-Host ("SIZE: {0}" -f $item.Length)
Write-Host ("SHA256: {0}" -f $hash)
Write-Host ("FILES: {0}" -f $files.Count)