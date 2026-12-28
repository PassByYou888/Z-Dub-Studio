# Install Z-Dub Studio into a Z-Series suite folder and register it with Z-UpdateCenter.
# Usage:
#   powershell -File installer\install.ps1 -SuiteRoot "<SuiteRoot>"
param(
  [Parameter(Mandatory)][string]$SuiteRoot,
  [string]$PackageDir = ''
)
$ErrorActionPreference = 'Stop'
if ($PackageDir -eq '') { $PackageDir = Split-Path -Parent $PSScriptRoot }
$id = 'z-dub-studio'
$name = 'Z-Dub Studio'
$version = '0.3.0'
$target = Join-Path $SuiteRoot ('tools\' + $id)
New-Item -ItemType Directory -Force -Path $target | Out-Null
$gui = Join-Path $PackageDir 'bin\zdubstudio.exe'
if (-not (Test-Path -LiteralPath $gui)) { throw "Missing package binary: $gui" }
New-Item -ItemType Directory -Force -Path (Join-Path $target 'bin') | Out-Null
Copy-Item -LiteralPath $gui -Destination (Join-Path $target 'bin\zdubstudio.exe') -Force
$cfgExample = Join-Path $PackageDir 'config\settings.ini.example'
if (Test-Path -LiteralPath $cfgExample) {
  $cfgDst = Join-Path $target 'bin\settings.ini'
  if (-not (Test-Path -LiteralPath $cfgDst)) { Copy-Item -LiteralPath $cfgExample -Destination $cfgDst -Force }
}
foreach ($dir in @('tools','installer','docs','src','scripts','app','config','tests')) {
  $src = Join-Path $PackageDir $dir
  if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $target $dir) -Recurse -Force }
}
foreach ($doc in @('README.md','README_en.md','LICENSE','CHANGELOG.md','PLATFORM_COMPATIBILITY.md','THIRD_PARTY_NOTICES.md','llms.txt','pmmake.pms')) {
  $src = Join-Path $PackageDir $doc
  if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $target $doc) -Force }
}
& (Join-Path $PSScriptRoot 'register_tool.ps1') -SuiteRoot $SuiteRoot -Id $id -Name $name -Version $version -InstallDir ('tools\' + $id)
Write-Host "Installed $name $version to $target"
Write-Host "Next: edit bin\settings.ini in the tool folder, then run bin\zdubstudio.exe or:"
Write-Host "  python tools\zdub_cli.py deps"
Write-Host "  python tools\zdub_cli.py run --input <video> --target-lang zh"