# Installs or updates one mod for one build: from a GitHub repository's releases, or from a file you
# downloaded (.dll, .asi or .zip). The launcher runs it in its own window; it can also be run by hand:
#   powershell -ExecutionPolicy Bypass -File lib\Install-Mod.ps1 -Build VODKA -Repo owner/name
#   powershell -ExecutionPolicy Bypass -File lib\Install-Mod.ps1 -Build VODKA -File C:\Downloads\mod.zip
#
# Steps (it stops at the first problem; the build's folder doesn't change before step 5):
#   1. Refuses read-only builds and builds whose game is running.
#   2. GitHub: reads the release and downloads its .asi/.dll/.zip, checking the SHA-256 against the
#      release's checksum file or GitHub's own record of the file. Without either it is refused unless
#      -AllowNoChecksum (the launcher asks you). A file of yours is used as it is.
#   3. Unpacks a .zip (a "mods" folder or a single top folder inside it is unwrapped).
#   4. Scans the files with Microsoft Defender and prints the SHA-256 of each .dll/.asi.
#   5. Update of a mod added before: moves its old files to backup-mods\<name>-<old version>\.
#      Install: refuses if any file would replace one that belongs to another mod.
#   6. Copies the files into mods\ (or mods-disabled\ if the mod was switched off) and records them.
param(
    [Parameter(Mandatory)][string]$Build,
    [string]$Repo,
    [string]$File,
    [string]$ModName,
    [string]$Asset,
    [string]$Tag,
    [switch]$AllowNoChecksum,
    [switch]$NoPause
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'Common.ps1')

$logDir = Join-Path $LauncherRoot 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
Start-Transcript -Path (Join-Path $logDir ("mod-" + ($Build -replace '[^A-Za-z0-9_.-]', '_') + '.log')) -Append | Out-Null
$failed = $false
$work = Join-Path ([IO.Path]::GetTempPath()) ("launcher-mod-" + [guid]::NewGuid().ToString('N'))
try {
    # 1. Checks.
    $cfg = Read-Config
    $b = $cfg.builds | Where-Object name -eq $Build | Select-Object -First 1
    if (-not $b) { throw "No build named $Build in builds.json." }
    if (Get-Prop $b 'readOnly' $false) { throw "$Build is read-only in the launcher: mods aren't managed for it." }
    if (-not (Test-Path $b.folder)) { throw "$($b.folder) does not exist." }
    if (Test-BuildRunning $b) { throw 'Close the game first.' }
    if ($Repo) { $Repo = ConvertTo-RepoName $Repo }
    if (-not $ModName -and ($Repo -or $File)) {
        $ModName = if ($Repo) { ($Repo -split '/')[1] } else { [IO.Path]::GetFileNameWithoutExtension($File) }
    }
    $old = if ($ModName) { Get-ModRecords $b | Where-Object name -eq $ModName | Select-Object -First 1 }
    if (-not $Repo -and -not $File -and $old -and (Get-Prop $old 'repo' '')) { $Repo = $old.repo }
    if (-not $Repo -and -not $File) { throw 'Give -Repo or -File (or -ModName of a mod added from GitHub).' }
    New-Item -ItemType Directory $work | Out-Null

    # 2. Get the payload.
    $tagName = ''
    if ($Repo -and -not $File) {
        $release = Get-GitHubRelease $Repo $Tag
        $tagName = $release.tag_name
        Write-Host "$ModName from github.com/$Repo for $Build"
        Write-Host "Installed: $(if ($old) { Get-Prop $old 'tag' '(unknown)' } else { '(new)' })"
        Write-Host "Release:   $tagName  (published $($release.published_at))"
        if ($old -and (Test-SameVersion (Get-Prop $old 'tag' '') $tagName)) { Write-Host 'Already up to date.'; return }
        if (-not $Asset -and $old) { $Asset = Get-Prop $old 'asset' '' }
        $pick = Select-ModAsset $release $Asset
        if (-not $pick) { throw "Release $tagName has no .asi, .dll or .zip download. (.7z/.rar and installers aren't supported.)" }
        $Asset = $pick.name
        $payload = Join-Path $work $pick.name
        Write-Host "Downloading $($pick.name) ($([math]::Round($pick.size / 1KB)) KB)..."
        Invoke-WebRequest -Uri $pick.browser_download_url -OutFile $payload -UseBasicParsing -Headers @{ 'User-Agent' = 'game-launcher' }
        $actual = Get-Sha256 $payload
        $expected = $null; $from = $null
        $sums = $release.assets | Where-Object { $_.name -match '(?i)sha256|checksum|sums' } | Select-Object -First 1
        if ($sums) {
            $sf = Join-Path $work 'sums.txt'
            Invoke-WebRequest -Uri $sums.browser_download_url -OutFile $sf -UseBasicParsing -Headers @{ 'User-Agent' = 'game-launcher' }
            $line = Get-Content $sf | Where-Object { $_ -match [regex]::Escape($pick.name) } | Select-Object -First 1
            if ($line -match '([0-9A-Fa-f]{64})') { $expected = $Matches[1].ToUpper(); $from = $sums.name }
        }
        $digest = Get-Prop $pick 'digest' ''
        if (-not $expected -and $digest -match '^sha256:([0-9a-fA-F]{64})$') { $expected = $Matches[1].ToUpper(); $from = "GitHub's record of the file" }
        if ($expected) {
            if ($expected -ne $actual) { throw "Checksum mismatch: $from says $expected, the download is $actual. Nothing changed." }
            Write-Host "Checksum OK against $from ($actual)"
        } elseif ($AllowNoChecksum) { Write-Warning "No checksum to compare against; installing anyway as you chose. SHA-256: $actual" }
        else { throw 'This release has no checksum to verify the download against. Nothing changed. (The launcher can install it anyway if you confirm.)' }
    } else {
        if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { throw "No file at $File." }
        if ($File -notmatch '(?i)\.(asi|dll|zip)$') { throw 'Only .asi, .dll or .zip files can be added. (.7z/.rar: unpack it first and add the .asi/.dll.)' }
        Write-Host "$ModName from $File for $Build"
        $payload = Join-Path $work (Split-Path -Leaf $File)
        Copy-Item -LiteralPath $File $payload
        $Repo = ''; $tagName = (Get-Item -LiteralPath $File).LastWriteTime.ToString('yyyy-MM-dd')
    }

    # 3. Unpack.
    $stage = Join-Path $work 'stage'
    New-Item -ItemType Directory $stage | Out-Null
    if ($payload -match '(?i)\.zip$') {
        $x = Join-Path $work 'x'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($payload, $x)
        for ($i = 0; $i -lt 3; $i++) {
            $top = @(Get-ChildItem $x -Force)
            $modsDir = $top | Where-Object { $_.PSIsContainer -and $_.Name -ieq 'mods' } | Select-Object -First 1
            if ($modsDir) { $x = $modsDir.FullName; break }
            if ($top.Count -eq 1 -and $top[0].PSIsContainer) { $x = $top[0].FullName } else { break }
        }
        Get-ChildItem $x -Force | Copy-Item -Destination $stage -Recurse
    } else { Copy-Item $payload $stage }
    $files = @(Get-ChildItem $stage -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($stage.Length + 1) })
    if (-not $files) { throw 'The download is empty.' }
    $code = @($files | Where-Object { $_ -match '(?i)\.(asi|dll)$' })
    if (-not $code) { Write-Warning 'There is no .asi or .dll in it. If it is a VISE script pack, it may need VISE''s own folder instead.' }
    $exes = @($files | Where-Object { $_ -match '(?i)\.(exe|bat|cmd|ps1|vbs|msi)$' })
    if ($exes) { Write-Warning "It contains programs or scripts, which the game never runs from mods\: $($exes -join ', ')" }

    # 4. Scan.
    $mp = Find-Defender
    if ($mp) {
        Write-Host 'Scanning with Microsoft Defender...'
        & $mp -Scan -ScanType 3 -File $stage -DisableRemediation | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Defender reported a problem (exit $LASTEXITCODE). Nothing changed. Check Windows Security > Protection history." }
        Write-Host 'Defender: no threats found.'
    } else { Write-Warning 'Microsoft Defender command-line scanner not found; skipping the scan.' }
    foreach ($c in $code) {
        $h = Get-Sha256 (Join-Path $stage $c)
        Write-Host "$c SHA-256: $h"
        Write-Host "  second opinion: https://www.virustotal.com/gui/file/$h"
    }

    # 5. Make room: back up the old version, refuse to overwrite other mods' files.
    $r_ = Get-ModRoots $b; $onRoot = $r_.On; $offRoot = $r_.Off
    $wasOff = $false
    if ($old) {
        $oldMod = Get-ModList $b | Where-Object { -not $_.Manual -and $_.Name -eq $ModName } | Select-Object -First 1
        $wasOff = $oldMod -and $oldMod.Present -and -not $oldMod.Enabled
        $label = (Get-Prop $old 'tag' 'old') -replace '[^A-Za-z0-9_.-]', '_'
        $bk = Join-Path $b.folder ("backup-mods\$($ModName -replace '[^A-Za-z0-9_.-]', '_')-$label-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        $root = if ($wasOff) { $offRoot } else { $onRoot }
        if ($oldMod -and $oldMod.Present) { Move-ModFiles $root $bk @($old.files); Write-Host "Old version moved to $bk" }
    }
    $dest = if ($wasOff) { $offRoot } else { $onRoot }
    $taken = @()
    foreach ($f in $files) {
        if ((Test-Path (Join-Path $onRoot $f)) -or (Test-Path (Join-Path $offRoot $f))) { $taken += $f }
    }
    if ($taken) {
        if ($old -and $bk -and (Test-Path $bk)) { Move-ModFiles $bk $root @($old.files) }
        throw "These files already belong to another mod: $($taken -join ', '). Nothing changed. Remove that mod first if this one replaces it."
    }

    # 6. Install and record.
    foreach ($f in $files) {
        $d = Join-Path $dest $f
        New-Item -ItemType Directory -Force (Split-Path -Parent $d) | Out-Null
        Copy-Item -LiteralPath (Join-Path $stage $f) $d
        if ((Get-Sha256 (Join-Path $stage $f)) -ne (Get-Sha256 $d)) { throw "$f did not copy correctly." }
    }
    $cfg = Read-Config
    $b = $cfg.builds | Where-Object name -eq $Build | Select-Object -First 1
    $rec = [pscustomobject]@{ name = $ModName; repo = $Repo; asset = $(if ($Repo) { $Asset } else { '' }); tag = $tagName; files = @($files) }
    $b | Add-Member mods @(@(Get-ModRecords $b | Where-Object name -ne $ModName) + $rec) -Force
    Save-Config $cfg
    Write-Host ''
    Write-Host "$(if ($old) { 'Updated' } else { 'Installed' }) $ModName $tagName for $Build ($($files.Count) file(s) in $(Split-Path -Leaf $dest)\)$(if ($wasOff) { ', still switched off' })."
    Write-Host 'It loads the next time the game starts. If the game misbehaves, turn it off in the Mods tab to check.'
} catch {
    $failed = $true
    Write-Host ''
    Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    Stop-Transcript | Out-Null
    if (-not $NoPause) { Write-Host ''; Read-Host 'Press Enter to close' | Out-Null }
}
if ($failed) { exit 1 }
