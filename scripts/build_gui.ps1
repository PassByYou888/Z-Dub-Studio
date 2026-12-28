# Build the Z-Dub Studio LCL GUI.
#   1) pmmake generates / corrects app\zdubstudio.lpi from pmmake.pms
#   2) this script adds the DPI manifest block (Z-Studio 2.10 LCL baseline)
#   3) lazbuild emits the matching .res from that manifest and compiles to bin\
param(
  [switch]$Rebuild
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$pms = Join-Path $repo 'pmmake.pms'
$lpi = Join-Path $repo 'app\zdubstudio.lpi'
$pmmake = $env:ZUB_PMMAKE
if (-not $pmmake) {
  $c = Get-Command pmmake -ErrorAction SilentlyContinue
  if ($c) { $pmmake = $c.Source }
}
if (-not $pmmake) { throw 'pmmake not found: add it to PATH or set ZUB_PMMAKE.' }
$lazbuild = $env:ZUB_LAZBUILD
if (-not $lazbuild) {
  $c = Get-Command lazbuild -ErrorAction SilentlyContinue
  if ($c) { $lazbuild = $c.Source }
}
if (-not $lazbuild) { throw 'lazbuild not found: add it to PATH or set ZUB_LAZBUILD.' }

$pmmakeArgs = @($pms, '--build', '--mode=Release')
if ($Rebuild) { $pmmakeArgs += '--rebuild' }
& $pmmake @pmmakeArgs | Out-Host
if ($LASTEXITCODE -ne 0) { throw "pmmake build failed rc=$LASTEXITCODE" }

$text = [System.IO.File]::ReadAllText($lpi, [System.Text.Encoding]::UTF8)
if ($text -notmatch 'UseXPManifest') {
  $manifestBlock = "          <UseXPManifest Value=`"True`"/>`r`n          <XPManifest>`r`n            <DpiAware Value=`"True/PM_V2`"/>`r`n          </XPManifest></General>"
  $text = $text.Replace('        </General>', $manifestBlock)
  [System.IO.File]::WriteAllText($lpi, $text, (New-Object System.Text.UTF8Encoding($false)))
}

& $lazbuild --build-all $lpi | Out-Host
if ($LASTEXITCODE -ne 0) { throw "lazbuild failed rc=$LASTEXITCODE" }
Write-Host 'BUILD OK'