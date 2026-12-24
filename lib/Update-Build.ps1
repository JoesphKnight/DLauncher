# Installs or updates one build listed in builds.json from its GitHub releases.
# The launcher starts it in its own window; it can also be run by hand:
#   powershell -ExecutionPolicy Bypass -File lib\Update-Build.ps1 -Name VODKA
#
# Steps (it stops at the first problem; nothing in the build's folder changes before step 5):
#   1. Refuses read-only builds and builds whose program is running.
#   2. Reads the release from GitHub (newest, or -Tag).
#   3. Downloads the zip and checks its SHA-256 against the release's checksum file
#      (a release without one is refused unless -AllowNoChecksum, which the launcher asks you about).
#   4. Unpacks it and scans it with Microsoft Defender.
#   5. Update: backs up the program files, data\ (saves, settings) and mods to backup-<old version>\.
#      Install: the folder must be new or empty.
#   6. Copies the program files in (never launchers or installers) and checks every file's hash.
#      Your folders and files (mods, mods-disabled, data, cache, logs, bindings.ini, play-*, backups)
#      are never replaced or emptied: if a release ships one, only files you don't have are added.
#   7. Fetches DLSS/FSR runtimes with the build's scripts\get-runtimes.ps1, if it has one and it changed.
#   8. Install: writes play-<name>.ps1/.cmd and, with -CopySavesFrom, copies saves from another build.
#      With -LinkDataFrom <folder> (install only), data\ and cache\ are links to <folder>\data and \cache instead:
#      the build shares AmericasLauncher's VODKA saves, settings and shader cache (made in step 5).
#   9. Reports the NVIDIA shader-heap setting for the build's program.
param(
    [Parameter(Mandatory)][string]$Name,
    [switch]$Install,
    [string]$Tag,
    [string]$CopySavesFrom,
    [string]$LinkDataFrom,
    [switch]$AllowNoChecksum,
    [switch]$SkipRuntimes,
    [switch]$NoPause
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'Common.ps1')

$logDir = Join-Path $LauncherRoot 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$safeName = $Name -replace '[^A-Za-z0-9_.-]', '_'
Start-Transcript -Path (Join-Path $logDir "update-$safeName.log") | Out-Null
$failed = $false
try {
    $cfg = Read-Config
    $build = $cfg.builds | Where-Object name -eq $Name | Select-Object -First 1
    if (-not $build) { throw "No build named $Name in builds.json." }
    $here = $build.folder.TrimEnd('\')
    $repo = Get-Prop $build 'repo' ''

    # 1. Safety checks.
    if (Get-Prop $build 'readOnly' $false) { throw "$Name is read-only in the launcher: it is never installed or updated here." }
    if (-not $repo) { throw "$Name has no GitHub repository set." }
    $exeName = Get-Prop $build 'exe' ''
    if ($exeName) {
        $running = Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exeName)) -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -and $_.Path.StartsWith($here, [StringComparison]::OrdinalIgnoreCase) }
        if ($running) { throw "$exeName from $here is running. Close the game first." }
    }
    if ($Install) {
        if ((Test-Path $here) -and (Get-ChildItem $here -Force | Select-Object -First 1)) { throw "$here is not empty. Pick a new folder for a new build." }
        $installed = $null
    } else {
        if (-not (Test-Path $here)) { throw "$here does not exist. Use Install for a new build." }
        $installed = Get-InstalledVersion $build
    }

    # 2. Release.
    $release = Get-GitHubRelease $repo $Tag
    $tagName = $release.tag_name
    Write-Host "$Name ($repo)"
    Write-Host "Installed: $(if ($installed) { $installed } else { '(new install)' })"
    Write-Host "Release:   $tagName  (published $($release.published_at))"
    if (-not $Install -and (Test-SameVersion $installed $tagName)) { Write-Host 'Already up to date.'; return }

    $assetName = Get-Prop $build 'asset' ''
    $zipAsset = if ($assetName) { $release.assets | Where-Object name -eq $assetName | Select-Object -First 1 }
                else { $release.assets | Where-Object { $_.name -match '(?i)\.zip$' -and $_.name -match '(?i)win' } | Select-Object -First 1 }
    if (-not $zipAsset) { $zipAsset = $release.assets | Where-Object { $_.name -match '(?i)\.zip$' } | Select-Object -First 1 }
    if (-not $zipAsset) { throw "Release $tagName has no .zip to install. (Installers like Setup.exe are not used.)" }
    $sumsName = Get-Prop $build 'sums' ''
    $sumAsset = if ($sumsName) { $release.assets | Where-Object name -eq $sumsName | Select-Object -First 1 }
                else { $release.assets | Where-Object { $_.name -match '(?i)sha256|checksum|sums' } | Select-Object -First 1 }

    # 3. Download and verify.
    $work = Join-Path ([IO.Path]::GetTempPath()) ("launcher-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $work | Out-Null
    try {
        $headers = @{ 'User-Agent' = 'game-launcher' }
        $zip = Join-Path $work $zipAsset.name
        Write-Host "Downloading $($zipAsset.name) ($([math]::Round($zipAsset.size / 1MB, 1)) MB)..."
        Invoke-WebRequest -Uri $zipAsset.browser_download_url -OutFile $zip -UseBasicParsing -Headers $headers
        $actual = Get-Sha256 $zip
        if ($sumAsset) {
            $sums = Join-Path $work 'sums.txt'
            Invoke-WebRequest -Uri $sumAsset.browser_download_url -OutFile $sums -UseBasicParsing -Headers $headers
            $line = Get-Content $sums | Where-Object { $_ -match [regex]::Escape($zipAsset.name) } | Select-Object -First 1
            if (-not $line -and @(Get-Content $sums | Where-Object { $_.Trim() }).Count -eq 1) { $line = (Get-Content $sums | Where-Object { $_.Trim() })[0] }
            $expected = if ($line -match '([0-9A-Fa-f]{64})') { $Matches[1].ToUpper() } else { $null }
            if (-not $expected) { throw "$($sumAsset.name) has no SHA-256 for $($zipAsset.name). Nothing changed." }
            if ($expected -ne $actual) { throw "Checksum mismatch: $($sumAsset.name) says $expected, the download is $actual. Nothing changed." }
            Write-Host "Checksum OK ($actual)"
        } elseif ($AllowNoChecksum) {
            Write-Warning "This release has no checksum file; installing anyway as you chose. Zip SHA-256: $actual"
        } else { throw "Release $tagName has no checksum file. Nothing changed. (The launcher can install it anyway if you confirm.)" }

        # 4. Unpack and scan.
        $new_ = Join-Path $work 'x'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $new_)
        $top = @(Get-ChildItem $new_ -Force)
        if ($top.Count -eq 1 -and $top[0].PSIsContainer) { $new_ = $top[0].FullName }   # zip with one top folder

        if (-not $exeName) {
            $exes = @(Get-ChildItem $new_ -Filter *.exe -File | Where-Object { -not (Test-Excluded $_.Name) })
            $repoShort = ($repo -split '/')[1]
            $pick = $exes | Where-Object { $_.BaseName -ieq $repoShort } | Select-Object -First 1
            if (-not $pick -and $exes.Count -eq 1) { $pick = $exes[0] }
            if (-not $pick) { throw "Could not tell which program to run ($(($exes | ForEach-Object Name) -join ', ')). Set ""exe"" for $Name in builds.json and try again." }
            $exeName = $pick.Name
        }
        if (-not (Test-Path (Join-Path $new_ $exeName))) { throw "The zip has no $exeName. Nothing changed." }

        $mp = Find-Defender
        if ($mp) {
            Write-Host 'Scanning with Microsoft Defender...'
            & $mp -Scan -ScanType 3 -File $new_ -DisableRemediation | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Defender reported a problem (exit $LASTEXITCODE). Nothing changed. Check Windows Security > Protection history." }
            Write-Host 'Defender: no threats found.'
        } else { Write-Warning 'Microsoft Defender command-line scanner not found; skipping the scan.' }
        $exeSha = Get-Sha256 (Join-Path $new_ $exeName)
        Write-Host "$exeName SHA-256: $exeSha"
        Write-Host "  second opinion: https://www.virustotal.com/gui/file/$exeSha"

        $program = @(Get-ChildItem $new_ -Force | Where-Object { -not (Test-Excluded $_.Name) })
        $skipped = @(Get-ChildItem $new_ -Force | Where-Object { Test-Excluded $_.Name })
        if ($skipped) { Write-Host "Not installed (launchers/installers): $(($skipped | ForEach-Object Name) -join ', ')" }

        # 5. Backup or new folder.
        $backup = $null
        if ($Install) {
            New-Item -ItemType Directory -Force $here | Out-Null
            if ($LinkDataFrom) {
                Set-SharedVodkaData $here $LinkDataFrom
                $sum = Get-SaveSummary (Join-Path $here 'data')
                Write-Host "Linked data\ and cache\ to $LinkDataFrom (shared with AmericasLauncher's VODKA)$(if ($sum.Mission) { ": '$($sum.Mission)', $(Format-Progress $sum.Progress) of the story" })."
            }
        } else {
            $label = if ($installed -and $installed -ne 'unknown') { $installed.TrimStart('v') } else { Get-Date -Format 'yyyyMMdd-HHmmss' }
            $backup = Join-Path $here "backup-v$label"
            if (Test-Path $backup) { $backup = "$backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') }
            New-Item -ItemType Directory $backup | Out-Null
            foreach ($item in $program) {
                if (Test-Protected $item.Name) { continue }
                $cur = Join-Path $here $item.Name
                if (Test-Path $cur) { Copy-Item $cur $backup -Recurse }
            }
            foreach ($keep in 'data', 'mods', 'mods-disabled') {
                $src = Join-Path $here $keep
                if (Test-Path $src) {
                    robocopy $src (Join-Path $backup $keep) /E /XD temp /NP /NFL /NDL /NJH /NJS | Out-Null
                    if ($LASTEXITCODE -ge 8) { throw "Backing up $keep failed (robocopy $LASTEXITCODE). Nothing changed." }
                }
            }
            Write-Host "Backup: $backup"
        }

        # 6. Install and verify.
        $oldRuntimes = Join-Path $here 'scripts\get-runtimes.ps1'
        $newRuntimes = Join-Path $new_ 'scripts\get-runtimes.ps1'
        $runtimesChanged = (Test-Path $newRuntimes) -and (-not (Test-Path $oldRuntimes) -or (Get-Sha256 $oldRuntimes) -ne (Get-Sha256 $newRuntimes))
        $restore = if ($backup) { " Restore from $backup." } else { '' }
        foreach ($item in $program) {
            $dst = Join-Path $here $item.Name
            if (Test-Protected $item.Name) {
                # Yours (mods, saves...): add only files that aren't there, never replace or delete.
                if ($item.PSIsContainer) {
                    robocopy $item.FullName $dst /E /XC /XN /XO /NP /NFL /NDL /NJH /NJS | Out-Null
                    if ($LASTEXITCODE -ge 8) { throw "Copying $($item.Name) failed (robocopy $LASTEXITCODE).$restore" }
                } elseif (-not (Test-Path $dst)) { Copy-Item $item.FullName $dst }
                Write-Host "Kept your $($item.Name) (the release ships one too; only files you didn't have were added)."
                continue
            }
            if ($item.PSIsContainer) {
                robocopy $item.FullName $dst /MIR /NP /NFL /NDL /NJH /NJS | Out-Null
                if ($LASTEXITCODE -ge 8) { throw "Copying $($item.Name) failed (robocopy $LASTEXITCODE).$restore" }
            } else { Copy-Item $item.FullName $dst -Force }
        }
        $bad = foreach ($f in Get-ChildItem $new_ -Recurse -File -Force) {
            $rel = $f.FullName.Substring($new_.Length)
            $first = ($rel.TrimStart('\') -split '\\')[0]
            if ((Test-Excluded $first) -or (Test-Protected $first)) { continue }
            if (-not (Test-Path ($here + $rel)) -or (Get-Sha256 $f.FullName) -ne (Get-Sha256 ($here + $rel))) { $rel }
        }
        if ($bad) { throw "These files did not copy correctly: $($bad -join ', ').$restore" }
        Set-Content -Path (Join-Path $here $VersionFileName) -Value @($tagName, $exeSha) -Encoding ASCII
        Write-Host 'Program files installed and verified.'

        # 7. Runtimes.
        if ($SkipRuntimes) { Write-Host 'Runtimes skipped (-SkipRuntimes).' }
        elseif ($runtimesChanged) {
            Write-Host 'Fetching DLSS/FSR/other runtimes with the build''s get-runtimes.ps1...'
            & powershell -NoProfile -ExecutionPolicy Bypass -File $oldRuntimes -Destination $here
            if ($LASTEXITCODE -ne 0) { Write-Warning "get-runtimes.ps1 failed (exit $LASTEXITCODE). The game may still run; try again later with: scripts\get-runtimes.ps1 -Destination `"$here`"" }
        } elseif (Test-Path $oldRuntimes) { Write-Host 'Runtime script unchanged; runtimes kept.' }

        # 8. New build: play script, settings in builds.json, saves.
        if ($Install) {
            $slug = ($Name.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
            $game = Get-Prop $cfg 'game' 'D:\GTA VI\game_scarlett_master.exe'
            $tpl = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'play-template.ps1'))
            $tpl = $tpl.Replace('__NAME__', $Name).Replace('__EXE__', $exeName).Replace('__GAME__', $game.Replace("'", "''"))
            [IO.File]::WriteAllText((Join-Path $here "play-$slug.ps1"), $tpl, (New-Object Text.UTF8Encoding $true))
            Set-Content -Path (Join-Path $here "play-$slug.cmd") -Encoding ASCII -Value @(
                '@echo off', "powershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0play-$slug.ps1`" %*", 'pause')
            Write-Host "Start files: play-$slug.cmd (Series S), play-$slug.cmd -SeriesX"

            $cfg = Read-Config
            $b = $cfg.builds | Where-Object name -eq $Name | Select-Object -First 1
            foreach ($kv in @(@('exe', $exeName), @('asset', $zipAsset.name), @('sums', $(if ($sumAsset) { $sumAsset.name } else { '' })),
                              @('play', "play-$slug.cmd"), @('playSeriesX', "play-$slug.cmd -SeriesX"), @('log', 'logs\play.log'))) {
                $b | Add-Member -NotePropertyName $kv[0] -NotePropertyValue $kv[1] -Force
            }
            Save-Config $cfg

            if ($CopySavesFrom) {
                $src = $cfg.builds | Where-Object name -eq $CopySavesFrom | Select-Object -First 1
                $srcData = if ($src) { Join-Path $src.folder 'data' } else { $null }
                if ($srcData -and (Test-Path $srcData)) {
                    $n = 0
                    foreach ($t in Get-ChildItem $srcData -Directory) {
                        foreach ($sub in 'saves', 'storage') {
                            $s = Join-Path $t.FullName $sub
                            if (Test-Path $s) {
                                robocopy $s (Join-Path $here "data\$($t.Name)\$sub") /E /NP /NFL /NDL /NJH /NJS | Out-Null
                                if ($LASTEXITCODE -ge 8) { throw "Copying saves from $CopySavesFrom failed (robocopy $LASTEXITCODE)." }
                                $n += @(Get-ChildItem $s -Recurse -File).Count
                            }
                        }
                    }
                    Write-Host "Copied $n save files from $CopySavesFrom (its folder was only read)."
                } else { Write-Warning "No saves found for $CopySavesFrom; skipped." }
            }
        }

        # 9. NVIDIA shader heap (needed to avoid the 0x887A0005 'device removed' crash on NVIDIA cards).
        $help = (cmd /c "`"$(Join-Path $here $exeName)`" --help 2>&1" | Out-String)
        if ($help -match 'nvprofile') {
            Get-ChildItem env:LARP_* | ForEach-Object { Remove-Item "env:$($_.Name)" }
            $env:LARP_CACHE_DIR = Join-Path $here 'cache'; $env:LARP_DATA_DIR = Join-Path $here 'data'
            $nv = (cmd /c "`"$(Join-Path $here $exeName)`" nvprofile 2>&1" | Out-String) -replace '\x1b\[[0-9;]*m', ''
            $code = $LASTEXITCODE
            $line = ($nv -split "`n") | Where-Object { $_ -match 'NVIDIA|shader heap' } | Select-Object -Last 1
            if ($line) { Write-Host ($line -replace '^.*?(INFO|WARN|ERROR)\s+\S+\s+', '').Trim() }
            if ($code -eq 2) { Write-Warning "The NVIDIA shader heap is not set for $exeName. In the launcher, click 'NVIDIA fix' (asks for administrator rights)." }
        }

        Write-Host ''
        if ($Install) { Write-Host "Installed $Name $tagName in $here. The first start translates shaders (can take 20 minutes)." }
        else {
            Write-Host "Updated $Name $installed -> $tagName. The first start may rebuild shaders."
            Write-Host "To go back: close the game and copy everything from $backup back into $here."
        }
    } finally {
        Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    }
} catch {
    $failed = $true
    Write-Host ''
    Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    Stop-Transcript | Out-Null
    if (-not $NoPause) { Write-Host ''; Read-Host 'Press Enter to close' | Out-Null }
}
if ($failed) { exit 1 }
