<#
.SYNOPSIS
  Builds a HebiBuild release: dist\HebiBuild-vX.Y.Z.zip (just HebiBuild.exe) + dist\HebiBuild-vX.Y.Z.zip.sha256,
  then prints how to publish it. It publishes NOTHING.

.DESCRIPTION
  Version = the VERSION file (e.g. 1.2.0); the GitHub release tag is v1.2.0. Run tools\check.ps1 first.
  Godot: $env:HEBIBUILD_GODOT, else the Steam install. Needs the Godot 4.7.2 export templates (the Steam editor has them
  under "Godot Engine\editor_data\export_templates"). The export runs on a scratch copy of the project, so the real
  folder never gets .godot caches. The in-app updater (Help > Check for updates) looks for exactly these two file names.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\make_release.ps1
#>
param([string]$Out = (Join-Path (Split-Path -Parent $PSScriptRoot) "dist"))
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$version = (Get-Content (Join-Path $root "VERSION") -Raw).Trim().TrimStart("v")
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "VERSION must look like 1.2.3 (got '$version')" }

function Find-Godot {
    if ($env:HEBIBUILD_GODOT -and (Test-Path $env:HEBIBUILD_GODOT)) { return $env:HEBIBUILD_GODOT }
    foreach ($b in @("C:\Program Files (x86)\Steam\steamapps\common\Godot Engine", "C:\Program Files\Steam\steamapps\common\Godot Engine")) {
        $p = Join-Path $b "godot.windows.opt.tools.64.exe"; if (Test-Path $p) { return $p }
    }
    throw "Godot 4.7 not found. Set HEBIBUILD_GODOT to the Godot exe."
}
$godot = Find-Godot
Write-Host "Godot: $godot"

$scratch = Join-Path $env:TEMP ("hebibuild_release_" + [guid]::NewGuid().ToString("N"))
$proj = Join-Path $scratch "project"
New-Item -ItemType Directory -Force $proj, (Join-Path $scratch "appdata"), (Join-Path $scratch "out") | Out-Null
$realAppData = $env:APPDATA
try {
    & robocopy $root $proj /E /XD .git .godot dist export _backup /XF *.exe *.zip *.apk *.pck /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }
    # Stamp the version into the exe's file properties.
    $pre = Join-Path $proj "export_presets.cfg"
    $cfg = Get-Content $pre -Raw
    $cfg = $cfg -replace 'application/file_version="[^"]*"', "application/file_version=`"$version.0`""
    $cfg = $cfg -replace 'application/product_version="[^"]*"', "application/product_version=`"$version.0`""
    [IO.File]::WriteAllText($pre, $cfg, (New-Object Text.UTF8Encoding $false))

    $env:APPDATA = Join-Path $scratch "appdata"
    $ErrorActionPreference = "Continue"
    & $godot --headless --path $proj --import 2>&1 | Out-Null
    $exe = Join-Path $scratch "out\HebiBuild.exe"
    $log = & $godot --headless --path $proj --export-release "Windows Desktop" $exe 2>&1 | Out-String
    $ErrorActionPreference = "Stop"
    if (-not (Test-Path $exe)) { Write-Host $log; throw "Export failed (are the Godot export templates installed?)" }
    if ($log -cmatch 'SCRIPT ERROR|Parse Error') { Write-Host $log; throw "Export reported script errors - run tools\check.ps1" }

    New-Item -ItemType Directory -Force $Out | Out-Null
    $name = "HebiBuild-v$version.zip"
    $zip = Join-Path $Out $name
    if (Test-Path $zip) { Remove-Item $zip -Force }
    Compress-Archive -LiteralPath $exe -DestinationPath $zip   # HebiBuild.exe at the zip root
} finally {
    $env:APPDATA = $realAppData
    Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue
}
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
$sum = "$zip.sha256"
[IO.File]::WriteAllText($sum, "$hash  $name`n", (New-Object Text.UTF8Encoding $false))

Write-Host ""
Write-Host ("Built {0} ({1:N1} MB)" -f $zip, ((Get-Item $zip).Length / 1MB))
Write-Host "SHA-256 $hash"
Write-Host ""
Write-Host "Nothing was published. To publish:"
Write-Host "  1. Commit + push VERSION (GitHub Desktop)."
Write-Host "  2. github.com/JZOUUU/HebiBuild > Releases > Draft a new release."
Write-Host "  3. Choose a new tag v$version (create it on publish), title `"HebiBuild v$version`"."
Write-Host "  4. Attach BOTH files from $Out :"
Write-Host "       $name"
Write-Host "       $name.sha256"
Write-Host "  5. Publish release. Installed copies then offer 'Update to v$version' under Help."
Write-Host "Both files must be attached with exactly these names, or the in-app updater will not offer the update."