# Updates the launcher itself from its GitHub releases (lib\launcher-update.json names the repository).
# The launcher starts it in its own window and closes; it can also be run by hand:
#   powershell -ExecutionPolicy Bypass -File lib\Update-Launcher.ps1
#
# Steps (it stops at the first problem, and nothing changes before step 6):
#   1. Refuses on the source copy (the one with tools\), which releases are made from.
#   2. Reads the newest release (or -Tag) and finds its dres-launcher-<version>.zip and SHA256SUMS.txt.
#   3. Downloads the zip and checks its SHA-256 against SHA256SUMS.txt (no checksum, no update).
#   4. Unpacks it, scans it with Microsoft Defender, and checks every file is one of the launcher's own
#      (Launcher.ps1, lib\, assets\, README...). Anything else in the zip stops the update.
#   5. Waits for the launcher to close.
#   6. Backs up the launcher files it will replace to backups\launcher-<old version>\, copies the new
#      ones in and checks each one. If anything fails, the backup is put back.
#   7. Starts the launcher again (with -Restart).
# Never touched: builds.json, launcher-state.json, scores.json, saves\, logs\, webview-data\, the AI model,
# and every build's own folder.
param(
    [string]$Tag,
    [int]$WaitPid,
    [switch]$Restart,
    [switch]$NoPause,
    [string]$LocalRelease   # testing: a folder with the release zip and SHA256SUMS.txt instead of GitHub
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'Common.ps1')
$root = $LauncherRoot
$logDir = Join-Path $root 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
Start-Transcript -Path (Join-Path $logDir 'update-launcher.log') | Out-Null
$failed = $false
$work = $null
try {
    # 1.
    if (Test-LauncherSource) { throw "This is the launcher's source copy (it has tools\): releases are made from it, so it is not updated from GitHub." }
    $current = Get-LauncherVersion
    $repo = Get-LauncherRepo
    if (-not $repo -and -not $LocalRelease) { throw 'No update repository is set (lib\launcher-update.json).' }

    # 2.
    $work = Join-Path ([IO.Path]::GetTempPath()) ('launcher-self-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $work | Out-Null
    if ($LocalRelease) {
        $zipFile = Get-ChildItem $LocalRelease -Filter 'dres-launcher-*.zip' | Where-Object Name -cmatch '^dres-launcher-\d+\.\d+\.\d+\.zip$' | Sort-Object Name | Select-Object -Last 1
        if (-not $zipFile) { throw "No dres-launcher-*.zip in $LocalRelease." }
        $tagName = 'v' + ($zipFile.BaseName -replace '^dres-launcher-', '')
        $zip = Join-Path $work $zipFile.Name; Copy-Item $zipFile.FullName $zip
        $sums = Join-Path $work 'SHA256SUMS.txt'; Copy-Item (Join-Path $LocalRelease 'SHA256SUMS.txt') $sums
        Write-Host "Launcher $current, release $tagName (local test folder $LocalRelease)"
    } else {
        $release = Get-GitHubRelease $repo $Tag
        $tagName = $release.tag_name
        Write-Host "Launcher $current, newest release $tagName from github.com/$repo (published $($release.published_at))"
        # Exactly dres-launcher-<this release's version>.zip (the release also carries Dres-Launcher-for-friends.zip).
        $want = "dres-launcher-$($tagName.TrimStart('vV')).zip"
        $zipAsset = $release.assets | Where-Object { $_.name -eq $want } | Select-Object -First 1
        $sumAsset = $release.assets | Where-Object name -eq 'SHA256SUMS.txt' | Select-Object -First 1
        if (-not $zipAsset) { throw "Release $tagName has no $want. Nothing changed." }
        if (-not $sumAsset) { throw "Release $tagName has no SHA256SUMS.txt, so the download can't be checked. Nothing changed." }
        # 3.
        $headers = @{ 'User-Agent' = 'game-launcher' }
        $zip = Join-Path $work $zipAsset.name
        Write-Host "Downloading $($zipAsset.name) ($([math]::Round($zipAsset.size / 1MB, 2)) MB)..."
        Invoke-WebRequest -Uri $zipAsset.browser_download_url -OutFile $zip -UseBasicParsing -Headers $headers
        $sums = Join-Path $work 'SHA256SUMS.txt'
        Invoke-WebRequest -Uri $sumAsset.browser_download_url -OutFile $sums -UseBasicParsing -Headers $headers
    }
    $version = $tagName.TrimStart('vV')
    if (-not $Tag -and -not (Test-NewerVersion $version $current)) { Write-Host "Already up to date ($current)."; return }

    $actual = Get-Sha256 $zip
    $line = Get-Content $sums | Where-Object { $_ -match [regex]::Escape((Split-Path -Leaf $zip)) } | Select-Object -First 1
    $expected = if ($line -match '([0-9A-Fa-f]{64})') { $Matches[1].ToUpper() } else { $null }
    if (-not $expected) { throw "SHA256SUMS.txt has no line for $(Split-Path -Leaf $zip). Nothing changed." }
    if ($expected -ne $actual) { throw "Checksum mismatch: SHA256SUMS.txt says $expected, the download is $actual. Nothing changed." }
    Write-Host "Checksum OK ($actual)"

    # 4.
    $new_ = Join-Path $work 'x'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $new_)
    $top = @(Get-ChildItem $new_ -Force)
    if ($top.Count -eq 1 -and $top[0].PSIsContainer) { $new_ = $top[0].FullName }
    $files = @(Get-ChildItem $new_ -Recurse -File -Force | ForEach-Object { [pscustomobject]@{ Rel = $_.FullName.Substring($new_.Length + 1); Full = $_.FullName } })
    $odd = @($files | Where-Object { $_.Rel -notmatch $LauncherFiles -or $_.Rel -match '\.\.' })
    if ($odd) { throw "The release has files that are not the launcher's own: $(($odd | Select-Object -First 5 | ForEach-Object Rel) -join ', '). Nothing changed." }
    foreach ($need in 'Launcher.ps1', 'lib\Common.ps1', 'version.txt') { if (-not ($files | Where-Object Rel -eq $need)) { throw "The release has no $need. Nothing changed." } }
    $inZip = ([IO.File]::ReadAllText((Join-Path $new_ 'version.txt'))).Trim()
    if ($inZip -ne $version) { throw "The release is tagged $tagName but its version.txt says $inZip. Nothing changed." }
    $mp = Find-Defender
    if ($mp) {
        Write-Host 'Scanning with Microsoft Defender...'
        & $mp -Scan -ScanType 3 -File $new_ -DisableRemediation | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Defender reported a problem (exit $LASTEXITCODE). Nothing changed. Check Windows Security > Protection history." }
        Write-Host 'Defender: no threats found.'
    } else { Write-Warning 'Microsoft Defender command-line scanner not found; skipping the scan.' }
    Write-Host "$($files.Count) launcher files, all checked."

    # 5.
    if ($WaitPid) {
        Write-Host 'Waiting for the launcher to close...'
        $p = Get-Process -Id $WaitPid -ErrorAction SilentlyContinue
        if ($p -and -not $p.WaitForExit(60000)) { throw 'The launcher did not close within a minute. Nothing changed; close it and run the update again.' }
    }

    # 6.
    $backup = Join-Path $root "backups\launcher-$current"
    if (Test-Path $backup) { $backup = "$backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') }
    $replaced = New-Object Collections.Generic.List[string]; $added = New-Object Collections.Generic.List[string]
    try {
        foreach ($f in $files) {
            $dst = Join-Path $root $f.Rel
            if (Test-Path -LiteralPath $dst) {
                if ((Get-Sha256 $dst) -eq (Get-Sha256 $f.Full)) { continue }
                $bk = Join-Path $backup $f.Rel
                New-Item -ItemType Directory -Force (Split-Path $bk) | Out-Null
                Copy-Item -LiteralPath $dst $bk
                $replaced.Add($f.Rel)
            } else { $added.Add($f.Rel) }
            New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
            Copy-Item -LiteralPath $f.Full $dst -Force
            if ((Get-Sha256 $dst) -ne (Get-Sha256 $f.Full)) { throw "$($f.Rel) did not copy correctly." }
        }
    } catch {
        Write-Warning "Update failed: $($_.Exception.Message). Putting the old files back..."
        foreach ($r in $replaced) { Copy-Item -LiteralPath (Join-Path $backup $r) (Join-Path $root $r) -Force }
        foreach ($a in $added) { Remove-Item -LiteralPath (Join-Path $root $a) -Force -ErrorAction SilentlyContinue }
        throw "The launcher is back to $current; nothing else changed."
    }
    Write-Host "Updated the launcher from $current to $version ($($replaced.Count) file(s) changed, $($added.Count) new)."
    if ($replaced.Count) { Write-Host "The old files are in $backup. To go back, copy them over the launcher folder." }
} catch {
    $failed = $true
    Write-Host ''
    Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    Stop-Transcript | Out-Null
}
# 7. Start it again (also after a failure, so the launcher isn't left closed).
if ($Restart) { Start-Process -FilePath (Join-Path $root 'Launcher.cmd') -WorkingDirectory $root }
if (-not $NoPause -and $failed) { Write-Host ''; Read-Host 'Press Enter to close' | Out-Null }
if ($failed) { exit 1 }
