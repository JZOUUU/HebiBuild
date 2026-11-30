<#
.SYNOPSIS
  Pre-push check for HebiBuild. Run it before every push:  powershell -ExecutionPolicy Bypass -File tools\check.ps1

.DESCRIPTION
  Copies the project to a scratch folder (Godot is never run in the real folder: it would create .godot caches and
  .uid files there) and, with APPDATA pointed at a temp folder (your real HebiBuild settings and scenes are never
  touched), runs with Godot headless:
    1. --import                      fails on import errors / missing resources
    2. tools\load_all.gd             loads every .gd / .tscn / .gdshader / .tres: fails on any parse error
    3. tools\updater_test.gd         unit-checks the updater (version compare, SHA-256, release parsing)
    4. tools\smoke_test.gd           starts the main scene for 30 frames: fails on any script error
  Exit code 0 = all good, 1 = something failed (details above). Does NOT run --selftest (it hangs headless
  without the model packs).
  Godot: $env:HEBIBUILD_GODOT, else the Steam install ("...\Godot Engine\godot.windows.opt.tools.64.exe").
#>
param([switch]$KeepScratch)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

function Find-Godot {
    if ($env:HEBIBUILD_GODOT -and (Test-Path $env:HEBIBUILD_GODOT)) { return $env:HEBIBUILD_GODOT }
    $names = "godot.windows.opt.tools.64.exe", "Godot.exe", "godot.exe"
    $bases = @("C:\Program Files (x86)\Steam\steamapps\common\Godot Engine", "C:\Program Files\Steam\steamapps\common\Godot Engine",
               "$env:USERPROFILE\HebiBuildAndroidTools\godot")
    foreach ($b in $bases) { foreach ($n in $names) { $p = Join-Path $b $n; if (Test-Path $p) { return $p } } }
    throw "Godot 4.7 not found. Set HEBIBUILD_GODOT to the Godot exe."
}
$godot = Find-Godot
Write-Host "Godot: $godot"

$scratch = Join-Path $env:TEMP ("hebibuild_check_" + [guid]::NewGuid().ToString("N"))
$proj = Join-Path $scratch "project"
$appdata = Join-Path $scratch "appdata"
New-Item -ItemType Directory -Force $proj, $appdata | Out-Null
& robocopy $root $proj /E /XD .git .godot dist export _backup /XF *.exe *.zip *.apk *.pck /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }

$realAppData = $env:APPDATA
$env:APPDATA = $appdata          # Godot's user:// lives under %APPDATA%\Godot\app_userdata
$failed = @()
# Output that means a real problem (the engine keeps going after these, so the exit code alone is not enough).
$bad = 'SCRIPT ERROR|Parse Error|Failed to load|Failed loading|Cannot open file|Could not (parse|load|open)|Invalid call|LOADALL FAIL|FAIL |UPDATER_TEST FAILED|Compile Error'

function Run-Step([string]$name, [string[]]$gargs, [switch]$ScanOutput) {
    Write-Host ""
    Write-Host "== $name" -ForegroundColor Cyan
    $ErrorActionPreference = "Continue"   # PS 5.1 turns native stderr into errors; we judge by the text instead
    $out = & $godot --headless --path $proj @gargs 2>&1 | Out-String
    $code = $LASTEXITCODE
    $hits = @($out -split "`r?`n" | Where-Object { $_ -cmatch $bad })
    if ($code -ne 0 -or $hits.Count -gt 0) {
        Write-Host $out
        Write-Host "FAILED: $name (exit $code, $($hits.Count) error line(s))" -ForegroundColor Red
        $script:failed += $name
    } else {
        $tail = @($out -split "`r?`n" | Where-Object { $_ -match '^(SMOKE|LOADALL|UPDATER_TEST)' })
        $tail | ForEach-Object { Write-Host $_ }
        Write-Host "ok: $name" -ForegroundColor Green
    }
}
try {
    Run-Step "import" @("--import")
    Run-Step "load every script/scene" @("--script", "res://tools/load_all.gd")
    Run-Step "updater unit check" @("--script", "res://tools/updater_test.gd")
    Run-Step "smoke test" @("--script", "res://tools/smoke_test.gd")
} finally {
    $env:APPDATA = $realAppData
    if (-not $KeepScratch) { Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "Scratch kept: $scratch" }
}
Write-Host ""
if ($failed.Count -gt 0) { Write-Host ("CHECK FAILED: " + ($failed -join ", ")) -ForegroundColor Red; exit 1 }
Write-Host "CHECK PASSED - safe to push." -ForegroundColor Green
exit 0