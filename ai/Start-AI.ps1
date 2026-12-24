# Starts the local AI (Qwen4-35B-A3B, 3-bit) with llama.cpp and opens its chat page in your browser.
# Only this PC can reach it (127.0.0.1:8090); nothing is sent anywhere. Close the window to stop it and free the
# memory. Don't run it while a game is running: the game needs the video memory.
#   -NoBrowser   start the server only (the launcher uses this)
#   -Stop        stop a running AI server
param([switch]$NoBrowser, [switch]$Stop, [int]$Port = 8090, [int]$Context = 16384)
$root = $PSScriptRoot
$exe = Join-Path $root 'llama\llama-server.exe'
$model = Join-Path $root 'models\Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf'   # llama.cpp finds part 2 itself
$mmproj = Join-Path $root 'models\mmproj-F16.gguf'

$running = Get-Process llama-server -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }
if ($Stop) { $running | Stop-Process -Force; "Stopped."; return }
if ($running) { "Already running (PID $($running.Id))."; if (-not $NoBrowser) { Start-Process "http://127.0.0.1:$Port/" }; return }
foreach ($f in $exe, $model, $mmproj) { if (-not (Test-Path $f)) { throw "$f is missing. Run Download-AI.ps1 first." } }
$game = Get-Process vodka, vodka-launcher, game_scarlett_master -ErrorAction SilentlyContinue
if ($game) { throw "A game is running ($($game[0].Name)). Close it first: both need the video memory." }

# The RTX 3070 has 8 GB: the shared layers and the context go on the GPU, the experts (most of the model) stay
# in RAM and run on the CPU. Only ~3B of the 35B parameters are used per word, so this is still quick.
$a = @('-m', "`"$model`"", '--mmproj', "`"$mmproj`"", '--host', '127.0.0.1', '--port', $Port,
       '-c', $Context, '-ngl', '99', '--cpu-moe', '-fa', 'on', '--jinja', '-t', '8',
       '--alias', 'Qwen4-35B-A3B')
$log = Join-Path $root 'server.log'
$p = Start-Process $exe -ArgumentList $a -WorkingDirectory (Split-Path $exe) -PassThru -WindowStyle $(if ($NoBrowser) { 'Hidden' } else { 'Minimized' }) -RedirectStandardError $log
"Loading the model (about a minute)... PID $($p.Id), log: $log"
for ($i = 0; $i -lt 240; $i++) {
    Start-Sleep 1
    if ($p.HasExited) { throw "llama-server stopped (code $($p.ExitCode)). See $log" }
    try { if ((Invoke-RestMethod "http://127.0.0.1:$Port/health" -TimeoutSec 2).status -eq 'ok') { "Ready after $i s."; break } } catch { }
}
if (-not $NoBrowser) { Start-Process "http://127.0.0.1:$Port/" }
