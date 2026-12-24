# Downloads the local AI for Dre's Launcher into this folder:
#   - llama.cpp b13550 for NVIDIA (CUDA 12.4) + NVIDIA runtime files  (github.com/ggml-org/llama.cpp)
#   - Qwen4-35B-A3B, 3-bit (UD-IQ3_XXS) + its image reader (mmproj)  (huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
# Safe to run again: finished files are skipped, half-finished ones resume. Every file is checked against its
# published SHA-256, then scanned with Microsoft Defender, before llama.cpp is unpacked into .\llama.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$dl = Join-Path $root 'downloads'; $models = Join-Path $root 'models'
New-Item -ItemType Directory -Force $dl, $models | Out-Null
$log = Join-Path $root 'download.log'
function Write-Log($m) { $l = "$(Get-Date -Format 'HH:mm:ss') $m"; Write-Host $l; Add-Content $log $l }

$gh = 'https://github.com/ggml-org/llama.cpp/releases/download/b13550'
$hf = 'https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main'
$files = @(
    @{ Url = "$gh/llama-b13550-bin-win-cuda-12.4-x64.zip";  Dir = $dl;     Size = 408029516;   Sha = 'b3feacb4abdaa00d908875267ec1029fb546c7d6d70a4bebae418ed138d6f8a5' }
    @{ Url = "$gh/cudart-llama-bin-win-cuda-12.4-x64.zip";  Dir = $dl;     Size = 391443627;   Sha = '8c79a9b226de4b3cacfd1f83d24f962d0773be79f1e7b75c6af4ded7e32ae1d6' }
    @{ Url = "$hf/mmproj-F16.gguf";                          Dir = $models; Size = 899283200;   Sha = '3805de49141d2695d7d399ec67766b9f9d9b5f7b00050c1f3e78b3793be77ac6' }
    @{ Url = "$hf/UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf"; Dir = $models; Size = 17214963808; Sha = 'baf836c679dd4613b4a91948a70e9aa7ca7ce4f5195083f9e46b60b6c0cd9f30' }
    @{ Url = "$hf/UD-IQ3_XXS/Qwen4-35B-A3B-UD-IQ3_XXS-00002-of-00002.gguf"; Dir = $models; Size = 11520258240; Sha = '419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4' }
)

Write-Log "Downloading $([math]::Round(($files | % Size | Measure-Object -Sum).Sum / 1GB, 1)) GB into $root"
foreach ($f in $files) {
    $name = Split-Path $f.Url -Leaf; $path = Join-Path $f.Dir $name; $ok = "$path.verified"
    if ((Test-Path $ok) -and (Test-Path $path) -and (Get-Item $path).Length -eq $f.Size) { Write-Log "$name already done"; continue }
    for ($try = 1; $try -le 5; $try++) {
        $have = if (Test-Path $path) { (Get-Item $path).Length } else { 0 }
        if ($have -ge $f.Size) { break }
        Write-Log "$name : $([math]::Round($have/1GB,2)) of $([math]::Round($f.Size/1GB,2)) GB, downloading (try $try)"
        & curl.exe -L --fail --retry 5 --retry-delay 5 -C - --silent --show-error -o $path $f.Url
        if ($LASTEXITCODE -ne 0) { Write-Log "  curl stopped with code $LASTEXITCODE"; Start-Sleep 10 }
    }
    if ((Get-Item $path).Length -ne $f.Size) { throw "$name is $((Get-Item $path).Length) bytes, expected $($f.Size)." }
    Write-Log "$name : checking SHA-256"
    $h = (Get-FileHash $path -Algorithm SHA256).Hash.ToLower()
    if ($h -ne $f.Sha) { Rename-Item $path "$name.bad" -Force; throw "$name checksum mismatch ($h). Renamed to $name.bad; run again to re-download." }
    Set-Content $ok $h
    Write-Log "$name : checksum OK"
}

Write-Log 'Scanning with Microsoft Defender'
$mp = Join-Path $env:ProgramFiles 'Windows Defender\MpCmdRun.exe'
$scan = & $mp -Scan -ScanType 3 -File $root -DisableRemediation 2>&1 | Out-String
Write-Log ($scan.Trim() -replace "`r?`n", ' | ')
if ($scan -notmatch 'found no threats') { throw 'Defender did not report a clean scan; nothing was unpacked.' }

$llama = Join-Path $root 'llama'
if (-not (Test-Path (Join-Path $llama 'llama-server.exe'))) {
    Write-Log 'Unpacking llama.cpp into .\llama'
    New-Item -ItemType Directory -Force $llama | Out-Null
    foreach ($z in 'llama-b13550-bin-win-cuda-12.4-x64.zip', 'cudart-llama-bin-win-cuda-12.4-x64.zip') { Expand-Archive (Join-Path $dl $z) $llama -Force }
}
Write-Log 'All done. Start it with Start-AI.ps1 (or from the launcher once it is added there).'
