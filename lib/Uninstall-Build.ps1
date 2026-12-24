# Uninstalls one build listed in builds.json. The launcher runs it in its own window after you confirm.
#   powershell -ExecutionPolicy Bypass -File lib\Uninstall-Build.ps1 -Name "VODKA Modded"
#
# Steps (it stops at the first problem):
#   1. Refuses while the build's game is running.
#   2. Copies its saves into the launcher's save library ("<name> (uninstalled <date>)"), unless -NoSaveCopy,
#      and checks the copy.
#   3. Deletes its shader cache (cache\) for good: it is only a cache, rebuilt by the game, and usually far
#      too big for the Recycle Bin.
#   4. Sends everything else in its folder (program, settings, mods, backups, logs) to the Recycle Bin, so
#      it can still be restored from there.
#   5. Sends desktop shortcuts that start something in that folder to the Recycle Bin too.
#   6. Takes it off the launcher's list.
param(
    [Parameter(Mandatory)][string]$Name,
    [switch]$NoSaveCopy,
    [switch]$NoPause
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Common.ps1')
$logDir = Join-Path $LauncherRoot 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
Start-Transcript -Path (Join-Path $logDir ("uninstall-" + ($Name -replace '[^A-Za-z0-9_.-]', '_') + '.log')) -Append | Out-Null
$failed = $false
try {
    $cfg = Read-Config
    $b = $cfg.builds | Where-Object name -eq $Name | Select-Object -First 1
    if (-not $b) { throw "No build named $Name in builds.json." }
    $folder = $b.folder.TrimEnd('\')
    if ($folder -notmatch '^[A-Za-z]:\\.+\\.+' -or $folder -ieq $LauncherRoot.TrimEnd('\')) { throw "Refusing to delete $folder (not a build folder)." }
    $game = Get-Prop $cfg 'game' ''
    if ($game -and $game.StartsWith($folder + '\', [StringComparison]::OrdinalIgnoreCase)) { throw "$folder holds the game files; not deleting it." }
    if (Test-BuildRunning $b) { throw "$Name is running. Close the game first." }
    foreach ($o in @($cfg.builds | Where-Object name -ne $Name)) {
        $oc = Get-Item -LiteralPath (Join-Path $o.folder 'cache') -Force -ErrorAction SilentlyContinue
        if ($oc -and ($oc.Attributes -band [IO.FileAttributes]::ReparsePoint) -and (@($oc.Target)[0].TrimEnd('\') -ieq (Join-Path $folder 'cache'))) {
            throw "$($o.name) shares $Name's shader cache. Uninstall $($o.name) first (or keep $Name)."
        }
    }
    Write-Host "Uninstalling $Name from $folder"

    # 2. Saves.
    if ((Test-Path $folder) -and -not $NoSaveCopy -and (Get-SaveSummary (Join-Path $folder 'data')).Files) {
        $copy = Save-SaveCopy $b "$Name (uninstalled $(Get-Date -Format 'yyyy-MM-dd'))"
        $a = @(Get-ChildItem (Join-Path $folder 'data') -Recurse -File -Force | Where-Object { $_.FullName -match '\\(saves|storage)\\' }).Count
        $c = @(Get-ChildItem (Join-Path $copy 'data') -Recurse -File -Force).Count
        if ($c -lt $a) { throw "The save copy has $c of $a files. Nothing deleted; the copy is in $copy." }
        $sum = Get-SaveSummary (Join-Path $copy 'data')
        Write-Host "Saves copied to the library: $(Split-Path -Leaf $copy) ($c files$(if ($sum.Mission) { ", '$($sum.Mission)' $(Format-Progress $sum.Progress)" }))"
    }

    if (Test-Path $folder) {
        Add-Type -AssemblyName Microsoft.VisualBasic
        # 3. Cache: deleted for good.
        $cache = Join-Path $folder 'cache'
        $link = Get-Item -LiteralPath $cache -Force -ErrorAction SilentlyContinue
        if ($link -and ($link.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            # A shared cache (a link to another build's cache): remove only the link, never what it points at.
            Write-Host "Its cache is a link ($(@($link.Target)[0])), shared with another build or AmericasLauncher; removing only the link."
            cmd /c rmdir "$cache"
            if (Test-Path $cache) { throw "Could not remove the cache link $cache. Nothing else was deleted." }
        }
        elseif (Test-Path $cache) {
            $mb = [math]::Round(((Get-ChildItem $cache -Recurse -File -Force | Measure-Object Length -Sum).Sum) / 1MB)
            Write-Host "Deleting the shader cache ($mb MB)..."
            Remove-Item -LiteralPath $cache -Recurse -Force
        }
        # Data shared with AmericasLauncher (a link): its saves were copied above; remove only the link, so the
        # saves and settings stay where AmericasLauncher keeps them.
        $data = Join-Path $folder 'data'
        $dl = Get-Item -LiteralPath $data -Force -ErrorAction SilentlyContinue
        if ($dl -and ($dl.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Write-Host "Its saves and settings are shared ($(@($dl.Target)[0])); removing only the link."
            cmd /c rmdir "$data"
            if (Test-Path $data) { throw "Could not remove the data link $data. Nothing else was deleted." }
        }
        # 4. The rest: Recycle Bin.
        $mb = [math]::Round(((Get-ChildItem $folder -Recurse -File -Force | Measure-Object Length -Sum).Sum) / 1MB)
        Write-Host "Sending the rest of $folder ($mb MB) to the Recycle Bin..."
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($folder, 'OnlyErrorDialogs', 'SendToRecycleBin')
        if (Test-Path $folder) { throw "$folder could not be removed completely (a file may be open). Close Explorer windows in it and try again." }
    } else { Write-Host "$folder no longer exists." }

    # 5. Desktop shortcuts into the folder.
    $shell = New-Object -ComObject WScript.Shell
    foreach ($desk in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory'))) {
        foreach ($lnk in Get-ChildItem $desk -Filter *.lnk -ErrorAction SilentlyContinue) {
            $s = $shell.CreateShortcut($lnk.FullName)
            if ("$($s.TargetPath) $($s.Arguments) $($s.WorkingDirectory)" -match [regex]::Escape($folder + '\') -or $s.TargetPath -ieq $folder) {
                try { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($lnk.FullName, 'OnlyErrorDialogs', 'SendToRecycleBin'); Write-Host "Removed desktop shortcut $($lnk.Name)" }
                catch { Write-Warning "Could not remove $($lnk.Name): $($_.Exception.Message)" }
            }
        }
    }

    # 6. Off the list.
    $cfg = Read-Config
    $cfg.builds = @($cfg.builds | Where-Object name -ne $Name)
    Save-Config $cfg
    Write-Host ''
    Write-Host "$Name is uninstalled. Its saves stay in the save library (Saves tab of any build)."
} catch {
    $failed = $true
    Write-Host ''
    Write-Host "FAILED: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    Stop-Transcript | Out-Null
    if (-not $NoPause) { Write-Host ''; Read-Host 'Press Enter to close' | Out-Null }
}
if ($failed) { exit 1 }
