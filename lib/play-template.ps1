# Starts __NAME__ with everything it writes kept inside this folder (made by the game launcher).
#   cache\         shader and pipeline cache (safe to delete)
#   data\          saves and settings.ini
#   logs\play.log  written anew at each launch
# The game folder is only read.
param([switch]$SeriesX, [switch]$NoMods)   # -NoMods: start without the .dll/.asi mods in mods\
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$title = '__GAME__'
if (-not (Test-Path -LiteralPath $title)) { throw "no game at $title" }

# Start clean: no LARP_* switches inherited from the shell.
Get-ChildItem env:LARP_* | ForEach-Object { Remove-Item "env:$($_.Name)" }
$env:LARP_CACHE_DIR = Join-Path $here 'cache'
$env:LARP_DATA_DIR  = Join-Path $here 'data'
foreach ($d in @(@('LARP_DLSS_PATH', 'dlss'), @('LARP_FSR_PATH', 'fsr'), @('LARP_STREAMLINE_DIR', 'streamline'))) {
    $p = Join-Path $here $d[1]
    if (Test-Path $p) { Set-Item "env:$($d[0])" $p }
}
$env:LARP_DS_TRIGGERS = '1'        # DualSense adaptive triggers
$env:LARP_PROMPTS = 'auto'         # button prompts follow the last-used controller or keyboard
if ($NoMods) { $env:LARP_NO_MODS = '1' }

# Graphics memory: matched to this PC's card at every start (so a new card is picked up by itself).
# The card's memory comes from its driver entry in the registry (WMI's AdapterRAM stops at 4 GB); the largest card wins.
$cardGB = 0
try {
    $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    foreach ($k in Get-ChildItem $cls -ErrorAction SilentlyContinue | Where-Object PSChildName -match '^\d{4}$') {
        $q = (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue).'HardwareInformation.qwMemorySize'
        if ($q -and [double]$q / 1GB -gt $cardGB) { $cardGB = [math]::Round([double]$q / 1GB, 1) }
    }
} catch { }
#   under 7.5 GB: below VODKA's 8 GB minimum; most relief, and a warning
#   7.5-10 GB:    8 GB cards (tested on an RTX 3070): keep fewer texture mips, lower the streaming target
#   10 GB and up: VODKA's own defaults (nothing set), which already fit the card
#   not found:    the 8 GB values, the safe side
$streamBudget = $null
if ($cardGB -eq 0 -or $cardGB -lt 10) {
    if ($cardGB -gt 0 -and $cardGB -lt 7.5) {
        $env:LARP_KEPT_MIPS_MB = '256'; $streamBudget = '2000'
        Write-Warning "This card has $cardGB GB of graphics memory; VODKA needs 8 GB. Expect low textures and stutter."
    } else { $env:LARP_KEPT_MIPS_MB = '512'; $streamBudget = '2500' }
}
$cardNote = if ($cardGB) { "$cardGB GB card" } else { 'card memory unknown' }
$cardNote += if ($streamBudget) { ": textures kept $env:LARP_KEPT_MIPS_MB MB, streaming target $streamBudget MB" } else { ": VODKA's default memory settings" }

$logs = Join-Path $here 'logs'
New-Item -ItemType Directory -Force $env:LARP_CACHE_DIR, $env:LARP_DATA_DIR, $logs | Out-Null
$log = Join-Path $logs 'play.log'
Set-Location $here

$console = if ($SeriesX) { 'series-x' } else { 'series-s' }
$args_ = @('run', "`"$title`"", '--execute', '--console', $console)
if ($streamBudget) { $args_ += @('--stream-budget', $streamBudget) }
Write-Host "__NAME__: $title as $console$(if ($NoMods) { ', mods off' })"
Write-Host "memory: $cardNote"
Write-Host "log: $log"
$sessionStart = Get-Date
$p = Start-Process -FilePath (Join-Path $here '__EXE__') -ArgumentList $args_ -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
$p.WaitForExit()
# One line per session for the game launcher (play time, crash explainer): start,end,seconds,exit code,console,mods off
try {
    $end = Get-Date
    Add-Content -Path (Join-Path $logs 'sessions.csv') -Encoding ASCII -Value ('{0:o},{1:o},{2},{3},{4},{5}' -f $sessionStart, $end, [int]($end - $sessionStart).TotalSeconds, $p.ExitCode, $console, [int][bool]$NoMods)
} catch { }
Get-Content "$log.err" | Add-Content $log
Remove-Item -LiteralPath "$log.err"
Write-Host "exit $($p.ExitCode)"
exit $p.ExitCode
