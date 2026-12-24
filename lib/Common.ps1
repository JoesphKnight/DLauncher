# Shared by Launcher.ps1 and Update-Build.ps1. Dot-source it.
$script:LauncherRoot = Split-Path -Parent $PSScriptRoot
$script:BuildsFile = Join-Path $script:LauncherRoot 'builds.json'
$script:VersionFileName = '.launcher-version.txt'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Get-Sha256([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $s = [IO.File]::OpenRead($Path)
    try { [BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '') } finally { $s.Dispose(); $sha.Dispose() }
}

function Read-Config {
    $raw = [IO.File]::ReadAllText($script:BuildsFile)
    $cfg = $raw | ConvertFrom-Json
    if (-not $cfg.builds) { $cfg | Add-Member builds @() -Force }
    $cfg.builds = @($cfg.builds | ForEach-Object { $_ })
    $cfg
}

function Save-Config($cfg) {
    $json = $cfg | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText($script:BuildsFile, $json, (New-Object Text.UTF8Encoding $false))
}

function Get-Prop($obj, [string]$name, $default = $null) {
    $p = $obj.PSObject.Properties[$name]
    if ($p -and $null -ne $p.Value -and "$($p.Value)" -ne '') { $p.Value } else { $default }
}

# Normalises "https://github.com/owner/name/..." or "owner/name" to "owner/name".
function ConvertTo-RepoName([string]$text) {
    $t = $text.Trim()
    if ($t -match 'github\.com[/:]([^/\s]+)/([^/\s#?]+)') { $t = "$($Matches[1])/$($Matches[2])" }
    $t = $t -replace '\.git$', '' -replace '/+$', ''
    if ($t -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw "Not a GitHub repository: $text (use owner/name or its github.com link)" }
    $t
}

# ---- The launcher's own version and updates ----
# version.txt holds the launcher's version (like 1.0.0). lib\launcher-update.json names the GitHub repository its
# releases come from ({"repo": "owner/name"}; empty = no updates). A copy with a tools\ folder is the source the
# releases are made from: it is never updated from GitHub (that would replace its own files with the release's).
# Only these paths are the launcher's program; an update may add or replace nothing else.
$script:LauncherFiles = '^(Launcher\.ps1|Launcher\.cmd|README\.txt|START HERE\.txt|version\.txt|lib\\.+|assets\\.+|ai\\(Download-AI\.ps1|Start-AI\.ps1|README\.txt))$'
function Get-LauncherVersion { $f = Join-Path $script:LauncherRoot 'version.txt'; if (Test-Path $f) { ([IO.File]::ReadAllText($f)).Trim() } else { '0.0.0' } }
function Get-LauncherRepo {
    $f = Join-Path $script:LauncherRoot 'lib\launcher-update.json'
    if (-not (Test-Path $f)) { return '' }
    try { $r = [string](([IO.File]::ReadAllText($f) | ConvertFrom-Json).repo) } catch { return '' }
    if ($r -match '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { $r } else { '' }
}
function Test-LauncherSource { Test-Path (Join-Path $script:LauncherRoot 'tools\Make-Release.ps1') }
# True when version $a is newer than $b (numbers compared part by part; a leading v is ignored).
function Test-NewerVersion([string]$a, [string]$b) {
    $pa = @(($a.TrimStart('vV') -split '[.-]') | ForEach-Object { $n = 0; [void][int]::TryParse($_, [ref]$n); $n })
    $pb = @(($b.TrimStart('vV') -split '[.-]') | ForEach-Object { $n = 0; [void][int]::TryParse($_, [ref]$n); $n })
    for ($i = 0; $i -lt [math]::Max($pa.Count, $pb.Count); $i++) {
        $x = if ($i -lt $pa.Count) { $pa[$i] } else { 0 }; $y = if ($i -lt $pb.Count) { $pb[$i] } else { 0 }
        if ($x -ne $y) { return $x -gt $y }
    }
    $false
}

function Get-GitHubRelease([string]$Repo, [string]$Tag) {
    $headers = @{ 'User-Agent' = 'game-launcher'; 'Accept' = 'application/vnd.github+json' }
    $api = if ($Tag) { "https://api.github.com/repos/$Repo/releases/tags/$Tag" } else { "https://api.github.com/repos/$Repo/releases/latest" }
    Invoke-RestMethod -Uri $api -Headers $headers -TimeoutSec 20
}

# Installed version: the tag the launcher wrote, if the exe it recorded is still the one in the folder;
# otherwise the first "## X.Y.Z" heading of CHANGELOG.md (how VODKA's own updater reads it).
function Get-InstalledVersion($build) {
    $folder = $build.folder
    $exe = Join-Path $folder (Get-Prop $build 'exe' '')
    $vf = Join-Path $folder $script:VersionFileName
    if ((Test-Path $vf) -and (Test-Path $exe)) {
        $lines = Get-Content $vf
        if ($lines.Count -ge 2 -and $lines[1].Trim() -eq (Get-Sha256 $exe)) { return $lines[0].Trim() }
    }
    $cl = Join-Path $folder 'CHANGELOG.md'
    if (Test-Path $cl) {
        $m = Select-String -Path $cl -Pattern '^## \[?v?(\d+\.\d+\.\d+)' | Select-Object -First 1
        if ($m) { return 'v' + $m.Matches[0].Groups[1].Value }
    }
    $bt = Join-Path $folder 'BUILD.txt'
    if (Test-Path $bt) {
        $m = Select-String -Path $bt -Pattern 'v(\d+\.\d+\.\d+[^\s]*)' | Select-Object -First 1
        if ($m) { return 'v' + $m.Matches[0].Groups[1].Value }
    }
    if (Test-Path $exe) { return 'unknown' }
    return $null
}

function Test-SameVersion([string]$a, [string]$b) {
    if (-not $a -or -not $b) { return $false }
    $a.Trim().TrimStart('v', 'V') -eq $b.Trim().TrimStart('v', 'V')
}

function Find-Defender {
    $mpDir = Get-ChildItem "$env:ProgramData\Microsoft\Windows Defender\Platform" -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName 'MpCmdRun.exe') } | Sort-Object Name -Descending | Select-Object -First 1
    $mp = if ($mpDir) { Join-Path $mpDir.FullName 'MpCmdRun.exe' } else { "$env:ProgramFiles\Windows Defender\MpCmdRun.exe" }
    if (Test-Path $mp) { $mp } else { $null }
}

# Names in a build's folder that belong to you, not to the release: an update never mirrors over them,
# deletes from them or overwrites a file in them. If a release ships one, only its new files are added.
$script:ProtectedNames = @('mods', 'mods-disabled', 'data', 'cache', 'logs', 'bindings.ini', '.launcher-version.txt')
function Test-Protected([string]$name) {
    ($script:ProtectedNames -contains $name.ToLowerInvariant()) -or $name -match '(?i)^backup-|^play-.*\.(ps1|cmd)$|^update-.*\.(ps1|cmd)$|^HOW-TO-UPDATE'
}

# Files a release ships that are never installed: auto-updating launchers and installers.
function Test-Excluded([string]$name) {
    $name -match '(?i)launcher.*\.exe$|setup.*\.exe$|^unins.*\.exe$|installer.*\.exe$'
}

# ---- Mods ----
# A build's mods live in <folder>\mods (on) and <folder>\mods-disabled (off). Mods added through the
# launcher are recorded in builds.json under the build's "mods" with the files they own; anything else
# in those folders is listed as a manual mod, one per top-level file or folder.
# Where a build loads mods from ("modsDir" in builds.json, default mods beside the program) and where
# switched-off mods wait (the same name with -disabled).
function Get-ModRoots($build) {
    $rel = Get-Prop $build 'modsDir' 'mods'
    $on = Join-Path $build.folder $rel
    @{ On = $on; Off = "$on-disabled" }
}

function Get-ModRecords($build) { @((Get-Prop $build 'mods' @()) | ForEach-Object { $_ } | Where-Object { $_ }) }

function Get-ModList($build) {
    $r_ = Get-ModRoots $build; $on = $r_.On; $off = $r_.Off
    $claimed = @{}
    $list = @()
    foreach ($r in Get-ModRecords $build) {
        $files = @($r.files)
        foreach ($f in $files) { $claimed[(($f -split '\\')[0]).ToLowerInvariant()] = $true }
        $enabled = [bool]($files | Where-Object { Test-Path (Join-Path $on $_) } | Select-Object -First 1)
        $present = [bool]($files | Where-Object { (Test-Path (Join-Path $on $_)) -or (Test-Path (Join-Path $off $_)) } | Select-Object -First 1)
        $list += [pscustomobject]@{ Name = $r.name; Enabled = $enabled; Present = $present; Repo = (Get-Prop $r 'repo' ''); Version = (Get-Prop $r 'tag' '');
            Source = $(if (Get-Prop $r 'repo' '') { "GitHub: $($r.repo)" } else { 'File' }); Files = $files; Manual = $false }
    }
    foreach ($root in @(@($on, $true), @($off, $false))) {
        if (-not (Test-Path $root[0])) { continue }
        foreach ($item in Get-ChildItem $root[0] -Force) {
            if ($claimed[$item.Name.ToLowerInvariant()]) { continue }
            $files = if ($item.PSIsContainer) { @(Get-ChildItem $item.FullName -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($root[0].Length + 1) }) } else { @($item.Name) }
            $list += [pscustomobject]@{ Name = $item.Name; Enabled = $root[1]; Present = $true; Repo = ''; Version = ''; Source = 'Manual (copied in by hand)'; Files = $files; Manual = $true }
        }
    }
    $list
}

# ---- FasterMP (multiplayer mod): invite codes and joining ----
# FasterMP's own rules, from its source (traidy2222/FasterMP, crates/larp-net/src/meet.rs and mods/sixm):
#  - A server's invite code is made from its certificate's SHA-256: the first 64 bits, as 12 letters of
#    ALPHABET in groups of 4 (sixm-xxxx-xxxx-xxxx). It holds no internet address.
#  - The game keeps its FasterMP files in %LOCALAPPDATA%\larp\mods-data\sixm. last-server.txt there is the
#    server it joins by itself at start (unless no-autojoin.txt is there, FasterMP's setting to turn that off).
#  - A game started with LARP_CONTROL=<file> runs "<id> mod sixm <command>" lines added to that file later.
$script:FmpAlphabet = '0123456789abcdefghjkmnpqrstvwxyz'
$script:GameControlFile = Join-Path $script:LauncherRoot 'logs\game-control.txt'
function Get-FasterMpDataDir { Join-Path $env:LOCALAPPDATA 'larp\mods-data\sixm' }
function Test-FasterMp($build) { Test-Path (Join-Path (Get-ModRoots $build).On 'sixm.dll') }
# An invite code as people type it (case, spaces and dashes don't matter, o reads as 0, i and l as 1); $null if it isn't one.
function Read-InviteCode([string]$text) {
    $s = "$text".Trim().ToLowerInvariant()
    if ($s.StartsWith('connect ')) { $s = $s.Substring(8).Trim() }
    if (-not $s.StartsWith('sixm')) { return $null }
    $c = ($s.Substring(4) -replace '[-\s_]', '').Replace('o', '0').Replace('i', '1').Replace('l', '1')
    if ($c.Length -ne 12 -or ($c.ToCharArray() | Where-Object { $script:FmpAlphabet.IndexOf($_) -lt 0 })) { return $null }
    "sixm-$($c.Substring(0,4))-$($c.Substring(4,4))-$($c.Substring(8,4))"
}
# The invite code of the server whose program is $serverExe (its certificate sits beside it); $null before its first start.
function Get-ServerInviteCode([string]$serverExe) {
    $cert = Join-Path (Split-Path $serverExe) 'sixm-server.cert'
    if (-not (Test-Path $cert)) { return $null }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $h = $sha.ComputeHash([IO.File]::ReadAllBytes($cert)) } finally { $sha.Dispose() }
    [uint64]$start = 0; foreach ($b in $h[0..7]) { $start = ($start -shl 8) -bor $b }
    $c = -join (0..11 | ForEach-Object { $script:FmpAlphabet[[int](($start -shr (59 - 5 * $_)) -band 31)] })
    "sixm-$($c.Substring(0,4))-$($c.Substring(4,4))-$($c.Substring(8,4))"
}
# Makes the next start of a FasterMP game join $code (FasterMP's own "join the last server at start").
# $false when the player turned that off in FasterMP's settings.
function Set-FasterMpStartJoin([string]$code) {
    $dir = Get-FasterMpDataDir
    New-Item -ItemType Directory -Force $dir | Out-Null
    $enc = New-Object Text.UTF8Encoding $false
    [IO.File]::WriteAllText((Join-Path $dir 'last-server.txt'), $code, $enc)
    [IO.File]::WriteAllText((Join-Path $dir 'last-server-mode.txt'), 'free', $enc)
    -not (Test-Path (Join-Path $dir 'no-autojoin.txt'))
}
# Sends a FasterMP console command to the running game (only one the launcher started reads the file).
function Send-FasterMpCommand([string]$command) {
    New-Item -ItemType Directory -Force (Split-Path $script:GameControlFile) | Out-Null
    $id = 'launcher' + [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    [IO.File]::AppendAllText($script:GameControlFile, "$id mod sixm $command`n", (New-Object Text.UTF8Encoding $false))
}

function Test-BuildRunning($build) {
    $exe = Get-Prop $build 'exe' ''
    if (-not $exe) { return $false }
    [bool](Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exe)) -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($build.folder.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) })
}

function Move-ModFiles([string]$fromRoot, [string]$toRoot, [string[]]$files) {
    foreach ($f in $files) {
        $src = Join-Path $fromRoot $f
        if (-not (Test-Path $src)) { continue }
        $dst = Join-Path $toRoot $f
        if (Test-Path $dst) { throw "$dst already exists; move it out of the way first." }
        New-Item -ItemType Directory -Force (Split-Path -Parent $dst) | Out-Null
        Move-Item -LiteralPath $src -Destination $dst
    }
    # Remove folders the move left empty.
    if (Test-Path $fromRoot) {
        Get-ChildItem $fromRoot -Recurse -Directory -Force | Sort-Object { $_.FullName.Length } -Descending |
            Where-Object { -not (Get-ChildItem $_.FullName -Force) } | ForEach-Object { Remove-Item -LiteralPath $_.FullName }
    }
}

function Set-ModEnabled($build, $mod, [bool]$on) {
    if (Test-BuildRunning $build) { throw 'Close the game before turning mods on or off.' }
    $r_ = Get-ModRoots $build; $onRoot = $r_.On; $offRoot = $r_.Off
    if ($on) { Move-ModFiles $offRoot $onRoot $mod.Files } else { Move-ModFiles $onRoot $offRoot $mod.Files }
}

# Sends a mod's files to the Recycle Bin and forgets its record.
function Remove-Mod($buildName, $mod) {
    $cfg = Read-Config
    $build = $cfg.builds | Where-Object name -eq $buildName | Select-Object -First 1
    if (Test-BuildRunning $build) { throw 'Close the game before removing a mod.' }
    Add-Type -AssemblyName Microsoft.VisualBasic
    $r_ = Get-ModRoots $build
    foreach ($root in $r_.On, $r_.Off) {
        $tops = @($mod.Files | ForEach-Object { ($_ -split '\\')[0] } | Select-Object -Unique)
        foreach ($f in $mod.Files) {
            $p = Join-Path $root $f
            if (Test-Path -LiteralPath $p -PathType Leaf) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($p, 'OnlyErrorDialogs', 'SendToRecycleBin') }
        }
        foreach ($t in $tops) {
            $p = Join-Path $root $t
            if ((Test-Path -LiteralPath $p -PathType Container) -and -not (Get-ChildItem $p -Recurse -File -Force)) { Remove-Item -LiteralPath $p -Recurse }
        }
    }
    if (-not $mod.Manual) {
        $build | Add-Member mods @(Get-ModRecords $build | Where-Object name -ne $mod.Name) -Force
        Save-Config $cfg
    }
}

# Which download of a mod's release to use: the one named, else a bare .asi/.dll, else a 64-bit zip
# (the game is 64-bit), else a Windows zip, else the first zip. Never debug-symbol (PDB) packages first.
function Select-ModAsset($release, [string]$name) {
    $usable = @($release.assets | Where-Object { $_.name -match '(?i)\.(asi|dll|zip)$' })
    if ($name) { $a = $usable | Where-Object name -eq $name | Select-Object -First 1; if ($a) { return $a } }
    foreach ($test in @({ $_.name -match '(?i)\.(asi|dll)$' -and $_.name -notmatch '(?i)(x86|win32|32bit)' },
                        { $_.name -match '(?i)(x64|win64|amd64|64bit|_64|-64)' -and ($_.name -notmatch '(?i)pdb' -or $_.name -match '(?i)nopdb') },
                        { $_.name -match '(?i)(x64|win64|amd64|64bit|_64|-64)' },
                        { $_.name -match '(?i)win' },
                        { $true })) {
        $a = $usable | Where-Object $test | Select-Object -First 1
        if ($a) { return $a }
    }
    $null
}

# ---- Saves ----
# Each build keeps the game's saves in <folder>\data\<title id>\saves and \storage. The save library
# (saves\ in the launcher's folder) holds copies: ones you make, and automatic ones taken before a load.
# "Loading" a save set into a build replaces that build's saves with the chosen set; by default the
# build keeps its own in-game settings profile (SettingsProfileSettings~*, storage\settings).
$script:SaveLibrary = Join-Path $script:LauncherRoot 'saves'

# Reads the header of every save slot (read-only). A slot is a SARC container under saves\; file "1" of its
# newest v<N> folder is a 296-byte header: offset 16 = save time (Unix seconds, 64-bit), offset 24 = story
# progress (32-bit fraction of the whole story), offset 36 = slot title in UTF-16 (the last mission,
# "(Autosave) ..." for the autosave slot SARC0015). Layout as documented by AmericasLauncher's SaveScanner.
function Read-SaveSlots([string]$dataRoot) {
    if (-not (Test-Path $dataRoot)) { return }
    # Searched from each <title>\saves folder itself: a saves folder can be a link (AmericasLauncher's shared
    # saves), and a recursive search does not step into a link it meets on the way.
    $savesDirs = @(Get-ChildItem -LiteralPath $dataRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'saves' } | Where-Object { Test-Path -LiteralPath $_ })
    foreach ($c in @($savesDirs | ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -Directory -Filter 'SARC*' -ErrorAction SilentlyContinue })) {
        $v = Get-ChildItem $c.FullName -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^[vV]\d+$' |
            Sort-Object { [int]$_.Name.Substring(1) } | Select-Object -Last 1
        if (-not $v) { continue }
        $hf = Join-Path $v.FullName '1'
        if (-not (Test-Path $hf)) { continue }
        try { $h = [IO.File]::ReadAllBytes($hf) } catch { continue }
        if ($h.Length -ne 296) { continue }
        $fileTime = (Get-Item $hf).LastWriteTime
        try { $t = [DateTimeOffset]::FromUnixTimeSeconds([BitConverter]::ToInt64($h, 16)).LocalDateTime } catch { $t = $fileTime }
        if ($t -lt [datetime]'2020-01-01' -or $t -gt (Get-Date).AddDays(1)) { $t = $fileTime }
        $title = [Text.Encoding]::Unicode.GetString($h, 36, 260).Split([char]0)[0].Trim()
        $auto = $c.Name -match '^SARC0015' -or $title -match '^\((Autosave|Auto)\)'
        $mission = ($title -replace '^\((Autosave|Auto)\)\s*', '').Trim()
        [pscustomobject]@{ Slot = ($c.Name -replace '~.*'); Mission = $mission; Auto = $auto; SavedAt = $t
            Progress = [BitConverter]::ToUInt32($h, 24) / 4294967296.0 }
    }
}

function Format-Progress($p) {
    if ($null -eq $p) { return '' }
    if ($p -ge 0.9995) { return '100%' }
    ($p * 100).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) + '%'
}

function Get-SaveSummary([string]$dataRoot) {
    $files = @()
    if (Test-Path $dataRoot) {
        foreach ($t in Get-ChildItem $dataRoot -Directory) {
            foreach ($sub in 'saves', 'storage') {
                $p = Join-Path $t.FullName $sub
                if (Test-Path $p) { $files += @(Get-ChildItem $p -Recurse -File -Force) }
            }
        }
    }
    $slots = @($files | Where-Object { $_.FullName -match '\\saves\\' } | ForEach-Object { if ($_.FullName -match '\\(SARC[0-9A-F]+)~') { $Matches[1] } } | Select-Object -Unique)
    $game = @($files | Where-Object { $_.FullName -notmatch 'SettingsProfileSettings~|\\storage\\settings\\' })
    $headers = @(Read-SaveSlots $dataRoot)
    $latest = $headers | Sort-Object SavedAt -Descending | Select-Object -First 1
    [pscustomobject]@{
        Files = $files.Count
        Slots = $slots.Count
        LastPlayed = if ($latest) { $latest.SavedAt } elseif ($game) { ($game | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime } else { $null }
        SizeMB = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB, 1)
        Mission = if ($latest) { $latest.Mission } else { '' }
        Progress = if ($headers) { ($headers | Measure-Object Progress -Maximum).Maximum } else { $null }
        SlotList = $headers
    }
}

# Every save set that can be loaded into $build: the other builds' current saves, then the library.
function Get-SaveSources($build) {
    $out = @()
    foreach ($b in (Read-Config).builds) {
        if ($b.name -eq $build.name) { continue }
        $root = Join-Path $b.folder 'data'
        $sum = Get-SaveSummary $root
        if ($sum.Files) { $out += [pscustomobject]@{ Kind = 'build'; Name = "$($b.name): current saves"; From = $b.name; Root = $root; Created = $null; Summary = $sum; Path = $null; Build = $b } }
    }
    if (Test-Path $script:SaveLibrary) {
        foreach ($d in Get-ChildItem $script:SaveLibrary -Directory | Sort-Object Name -Descending) {
            $info = $null
            $ij = Join-Path $d.FullName 'info.json'
            if (Test-Path $ij) { try { $info = [IO.File]::ReadAllText($ij) | ConvertFrom-Json } catch { } }
            $root = Join-Path $d.FullName 'data'
            $out += [pscustomobject]@{ Kind = 'copy'; Name = $(if ($info) { $info.name } else { $d.Name }); From = $(if ($info) { $info.from } else { '' })
                Root = $root; Created = $(if ($info) { [datetime]$info.created } else { $d.CreationTime }); Summary = (Get-SaveSummary $root); Path = $d.FullName; Build = $null }
        }
    }
    $out
}

function Copy-SaveTree([string]$fromRoot, [string]$toRoot, [bool]$keepSettings, [switch]$Mirror) {
    foreach ($t in Get-ChildItem $fromRoot -Directory) {
        foreach ($sub in 'saves', 'storage') {
            $src = Join-Path $t.FullName $sub
            $dst = Join-Path $toRoot "$($t.Name)\$sub"
            if (-not (Test-Path $src)) { continue }
            $xd = @()
            if ($keepSettings) { $xd = if ($sub -eq 'saves') { @('/XD', 'SettingsProfileSettings~*') } else { @('/XD', (Join-Path $src 'settings'), (Join-Path $dst 'settings')) } }
            $mode = if ($Mirror) { '/MIR' } else { '/E' }
            robocopy $src $dst $mode @xd /COPY:DAT /NP /NFL /NDL /NJH /NJS | Out-Null
            if ($LASTEXITCODE -ge 8) { throw "Copying $sub failed (robocopy $LASTEXITCODE)." }
        }
    }
}

# Copies a build's current saves into the library. Returns the new folder.
function Save-SaveCopy($build, [string]$name) {
    $root = Join-Path $build.folder 'data'
    if (-not (Get-SaveSummary $root).Files) { throw "$($build.name) has no saves to copy." }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safe = ($name -replace '[\\/:*?"<>|]', '_').Trim()
    if ($safe.Length -gt 60) { $safe = $safe.Substring(0, 60) }
    $dir = Join-Path $script:SaveLibrary "$stamp $safe"
    New-Item -ItemType Directory -Force (Join-Path $dir 'data') | Out-Null
    Copy-SaveTree $root (Join-Path $dir 'data') $false
    $info = [pscustomobject]@{ name = $name; from = $build.name; created = (Get-Date).ToString('o') }
    [IO.File]::WriteAllText((Join-Path $dir 'info.json'), ($info | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
    $dir
}

# Finds the game's saves under a folder someone picked: an old build's folder, its data folder, a title folder
# (like 7952987A) or a backup. Saves are <data root>\<title id>\saves\SARC*. Looks at most 5 folders deep and
# never follows links (a build's cache can be a link to 28 GB of shaders). Returns every data root found, the
# one with the newest save first. Only reads.
function Find-SaveData([string]$folder) {
    $roots = @{}
    $queue = New-Object Collections.Queue; $queue.Enqueue(@((Get-Item -LiteralPath $folder), 0)); $seen = 0
    while ($queue.Count -and $seen -lt 4000) {
        $d, $depth = $queue.Dequeue(); $seen++
        # saves\<user id>\<container id>\SARC*~<hash>: the SARC folders sit two levels under saves.
        if ($d.Name -eq 'saves' -and $d.Parent.Parent -and (Get-ChildItem -LiteralPath $d.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue } |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory -Filter 'SARC*' -ErrorAction SilentlyContinue } | Select-Object -First 1)) {
            $roots[$d.Parent.Parent.FullName] = $true; continue
        }
        if ($depth -ge 5) { continue }
        foreach ($c in Get-ChildItem -LiteralPath $d.FullName -Directory -Force -ErrorAction SilentlyContinue) {
            # Links are skipped, except a linked data or saves folder (a build sharing AmericasLauncher's data, or
            # AmericasLauncher's shared saves): those hold the saves themselves.
            if (($c.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $c.Name -notin 'data', 'saves') { continue }
            if ($c.Name -match '^(cache|shadercache|D3D12|dlss|fsr|xess|streamline|licenses|logs|\.git)$') { continue }
            $queue.Enqueue(@($c, ($depth + 1)))
        }
    }
    @($roots.Keys | ForEach-Object { [pscustomobject]@{ Root = $_; Summary = (Get-SaveSummary $_) } } |
        Where-Object { $_.Summary.Files } | Sort-Object { $_.Summary.LastPlayed } -Descending)
}

# AmericasLauncher keeps VODKA's program in its own git checkout (sources\vodka\target\release, rebuilt on every
# update) but its data (saves, settings.ini) and shader cache in one folder: the "VodkaRoot" of its config.json,
# or %LOCALAPPDATA%\larp by default (LARP_DATA_DIR = <root>\data, LARP_CACHE_DIR = <root>\cache). A portable
# AmericasLauncher keeps config.json next to itself; pass its folder as $alFolder. Returns $null when there is
# no VODKA data there. Only reads.
function Find-AmericasVodka([string]$alFolder) {
    $roots = New-Object Collections.Generic.List[string]
    $cfgFiles = @(Join-Path $env:LOCALAPPDATA 'AmericasLauncher\config.json')
    if ($alFolder) { $cfgFiles = @((Join-Path $alFolder 'LauncherData\AmericasLauncher\config.json'), (Join-Path $alFolder 'config.json')) + $cfgFiles }
    foreach ($f in $cfgFiles) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try { $j = [IO.File]::ReadAllText($f) | ConvertFrom-Json } catch { continue }
        $r = [string](Get-Prop $j 'VodkaRoot' '')
        if ($r -and [IO.Path]::IsPathRooted($r)) { $roots.Add($r) }
        if ($f -like '*\LauncherData\AmericasLauncher\config.json') { $roots.Add((Join-Path (Split-Path (Split-Path (Split-Path $f))) 'LauncherData\larp')) }
    }
    $roots.Add((Join-Path $env:LOCALAPPDATA 'larp'))
    foreach ($r in $roots) {
        $data = Join-Path $r 'data'
        if (-not (Test-Path -LiteralPath $data)) { continue }
        $sum = Get-SaveSummary $data
        $settings = @(Get-ChildItem -LiteralPath $data -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'settings.ini') })
        if (-not $sum.Files -and -not $settings) { continue }
        $cache = Join-Path $r 'cache'
        $cacheGB = if (Test-Path -LiteralPath $cache) { [math]::Round(((Get-ChildItem -LiteralPath $cache -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum) / 1GB, 1) } else { 0 }
        return [pscustomobject]@{ Root = (Get-Item -LiteralPath $r).FullName; Data = $data; Cache = $cache; CacheGB = $cacheGB; Summary = $sum }
    }
    $null
}

# Makes a build's data\ and cache\ links (junctions) to $root\data and $root\cache, so the build uses the same
# saves, settings and shader cache as AmericasLauncher's VODKA. Only for a new build: refuses when the build
# already has its own data or cache with anything in it. Nothing in $root is changed or moved.
function Set-SharedVodkaData([string]$buildFolder, [string]$root) {
    foreach ($n in 'data', 'cache') {
        $link = Join-Path $buildFolder $n; $target = Join-Path $root $n
        $cur = Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
        if ($cur -and ($cur.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            if (@($cur.Target)[0].TrimEnd('\') -ieq $target.TrimEnd('\')) { continue }
            throw "$link already links to $(@($cur.Target)[0])."
        }
        if ($cur) {
            if (Get-ChildItem -LiteralPath $link -Force | Select-Object -First 1) { throw "$link already has files; not linking it." }
            Remove-Item -LiteralPath $link   # an empty folder only
        }
        New-Item -ItemType Directory -Force $target | Out-Null
        New-Item -ItemType Junction -Path $link -Target $target | Out-Null
        $made = Get-Item -LiteralPath $link -Force
        if (-not ($made.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Could not link $link to $target." }
    }
}

# Copies the saves at $dataRoot (from Find-SaveData) into the library as a new copy named $name. The source
# folder is only read. Every copied file is checked. Returns the new library folder.
function Import-SaveFolder([string]$dataRoot, [string]$name, [string]$from) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safe = ($name -replace '[\\/:*?"<>|]', '_').Trim()
    if ($safe.Length -gt 60) { $safe = $safe.Substring(0, 60) }
    $dir = Join-Path $script:SaveLibrary "$stamp $safe"
    $to = Join-Path $dir 'data'
    New-Item -ItemType Directory -Force $to | Out-Null
    try {
        Copy-SaveTree $dataRoot $to $false
        foreach ($t in Get-ChildItem -LiteralPath $dataRoot -Directory) {
            foreach ($sub in 'saves', 'storage') {
                $s = Join-Path $t.FullName $sub; if (-not (Test-Path -LiteralPath $s)) { continue }
                foreach ($f in Get-ChildItem -LiteralPath $s -Recurse -File -Force) {
                    $d = Join-Path $to ($t.Name + '\' + $sub + $f.FullName.Substring($s.Length))
                    if (-not (Test-Path -LiteralPath $d) -or (Get-Sha256 $f.FullName) -ne (Get-Sha256 $d)) { throw "$($f.Name) did not copy correctly." }
                }
            }
        }
    } catch { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue; throw }
    $info = [pscustomobject]@{ name = $name; from = $from; created = (Get-Date).ToString('o') }
    [IO.File]::WriteAllText((Join-Path $dir 'info.json'), ($info | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
    $dir
}

# Replaces $build's saves with the set at $source (from Get-SaveSources). Backs up the current ones first.
function Import-SaveSet($build, $source, [bool]$keepSettings = $true) {
    if (Test-BuildRunning $build) { throw "Close $($build.name) before loading saves into it." }
    if ($source.Build -and (Test-BuildRunning $source.Build)) { throw "Close $($source.Build.name) first: its saves may be half-written while it runs." }
    if (-not $source.Summary.Files) { throw 'That save set is empty.' }
    $target = Join-Path $build.folder 'data'
    $backup = $null
    if ((Get-SaveSummary $target).Files) { $backup = Save-SaveCopy $build "$($build.name) before loading '$($source.Name)'" }
    New-Item -ItemType Directory -Force $target | Out-Null
    Copy-SaveTree $source.Root $target $keepSettings -Mirror
    # Check: every game file of the source is now in the target, byte for byte.
    foreach ($f in Get-ChildItem $source.Root -Recurse -File -Force) {
        $rel = $f.FullName.Substring($source.Root.Length)
        if ($keepSettings -and $rel -match 'SettingsProfileSettings~|\\storage\\settings\\') { continue }
        if ($rel -notmatch '\\(saves|storage)\\') { continue }
        $d = $target + $rel
        if (-not (Test-Path $d) -or (Get-Sha256 $f.FullName) -ne (Get-Sha256 $d)) { throw "$rel did not copy correctly.$(if ($backup) { " Your previous saves are in $backup." })" }
    }
    $backup
}

function Remove-SaveCopy($source) {
    if ($source.Kind -ne 'copy' -or -not $source.Path -or -not $source.Path.StartsWith($script:SaveLibrary, [StringComparison]::OrdinalIgnoreCase)) { throw 'Only copies in the save library can be deleted here.' }
    Add-Type -AssemblyName Microsoft.VisualBasic
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($source.Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
}

# ---- Videos: latest uploads of the YouTube channels in builds.json ("channels") ----
# Read from YouTube's public feed (no account or API key). Kept in videos-cache.json and asked again only
# when that is older than $VideoMaxAgeHours, so the list also shows offline.
$script:VideoCacheFile = Join-Path $script:LauncherRoot 'videos-cache.json'
$script:VideoMaxAgeHours = 6

function Get-ChannelFeed([string]$name, [string]$id) {
    $r = Invoke-WebRequest -Uri "https://www.youtube.com/feeds/videos.xml?channel_id=$id" -UseBasicParsing -TimeoutSec 20
    [xml]$x = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    $ns = New-Object Xml.XmlNamespaceManager $x.NameTable
    $ns.AddNamespace('a', 'http://www.w3.org/2005/Atom'); $ns.AddNamespace('yt', 'http://www.youtube.com/xml/schemas/2015'); $ns.AddNamespace('m', 'http://search.yahoo.com/mrss/')
    foreach ($e in $x.SelectNodes('/a:feed/a:entry', $ns)) {
        $vid = $e.SelectSingleNode('yt:videoId', $ns).InnerText
        $st = $e.SelectSingleNode('m:group/m:community/m:statistics', $ns)
        [pscustomobject]@{ Channel = $name; Id = $vid; Title = $e.SelectSingleNode('a:title', $ns).InnerText
            Published = ([datetime]$e.SelectSingleNode('a:published', $ns).InnerText).ToUniversalTime().ToString('o')
            Views = $(if ($st) { [long]$st.GetAttribute('views') } else { 0 }) }
    }
}

function Read-VideoCache {
    if (Test-Path $script:VideoCacheFile) { try { return [IO.File]::ReadAllText($script:VideoCacheFile) | ConvertFrom-Json } catch { } }
    $null
}

# Returns the cache, fetching first when it is missing, stale, or -Force.
function Update-VideoCache($channels, [switch]$Force) {
    $c = Read-VideoCache
    $fresh = $c -and $c.fetchedAt -and ((Get-Date).ToUniversalTime() - ([datetime]$c.fetchedAt).ToUniversalTime()).TotalHours -lt $script:VideoMaxAgeHours
    if ($fresh -and -not $Force) { return $c }
    $videos = @(); $errors = @()
    foreach ($ch in @($channels)) {
        try { $videos += @(Get-ChannelFeed $ch.name $ch.id) } catch { $errors += "$($ch.name): $(($_.Exception.Message -split "`n")[0])" }
    }
    if (-not $videos -and $c) { $c | Add-Member error ($errors -join '; ') -Force; return $c }   # offline: keep the old list
    $new = [pscustomobject]@{ fetchedAt = (Get-Date).ToUniversalTime().ToString('o'); error = ($errors -join '; ')
        videos = @($videos | Sort-Object Published -Descending) }
    [IO.File]::WriteAllText($script:VideoCacheFile, ($new | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
    $new
}

# PortWatch's leaderboard ("The race" on portwatch-vi.xyz): builds tested by the PortWatch Lab community, ranked
# the way the site ranks them (Lab score, then testers; retired builds and builds with under 25 testers left out).
# Kept in race-cache.json and fetched again when that is older than $RaceMaxAgeMinutes (PortWatch rescores every ~15 min).
$script:RaceCacheFile = Join-Path $script:LauncherRoot 'race-cache.json'
$script:RaceMaxAgeMinutes = 30

function Read-RaceCache {
    if (Test-Path $script:RaceCacheFile) { try { return [IO.File]::ReadAllText($script:RaceCacheFile) | ConvertFrom-Json } catch { } }
    $null
}

# Which card brands and systems a build runs on, by PortWatch's own rules (lab-engine.js): a brand or system with
# 5+ reports counts when its fps is at least half the best one's; the developer's own tags (platforms, gpus) add
# to that, and one picked system means that system only; builds with no Windows reports are assumed to be Windows.
$script:RaceGpuClaims = @{ 'victory-intel' = 'Intel'; 'clancy-larp' = 'Intel'; 'larp-amd' = 'Intel'; 'larp-amd-rdna1' = 'Intel'; 'port-live' = 'Intel'
    projectmattia = 'Intel'; leila = 'Intel'; longroad = 'Intel'; 'victory-lite' = 'Intel'; jlvi = 'Intel'; miamivice = 'Intel'; palmline = 'Intel' }
$script:RacePlatforms = @{ 'victory-xmem' = 'Linux'; vktory = 'Linux'; slaktarnvi = 'Linux'; victorynvidialinux = 'Linux'; pengvin = 'Linux' }
function Get-RaceRunsOn($b, [string]$key, [string[]]$names) {
    $src = if ((Get-Prop $b 'rt' '') -eq 'on' -or -not $b.modes -or -not $b.modes.on) { $b } else { $b.modes.on }
    $rows = @(); $tbl = Get-Prop $src $key $null
    if ($tbl) { foreach ($p in $tbl.PSObject.Properties) { if ($names -contains $p.Name -and [int]$p.Value.reports -ge 5 -and $null -ne $p.Value.fps) { $rows += [pscustomobject]@{ name = $p.Name; fps = [double]$p.Value.fps } } } }
    if (-not $rows) { return @() }
    $best = ($rows | Measure-Object fps -Maximum).Maximum
    @($names | Where-Object { $n = $_; $rows | Where-Object { $_.name -eq $n -and $_.fps -ge $best * 0.5 } })
}
function Get-RaceSystems($b, [string]$id) {
    $dev = @(@(Get-Prop $b 'platforms' @()) | Where-Object { $_ -in 'Windows', 'Linux' })
    $only = if ($dev.Count -eq 1) { $dev[0] } elseif (-not $dev -and $script:RacePlatforms[$id]) { $script:RacePlatforms[$id] }
    if ($only) { return @($only) }
    $list = @(Get-RaceRunsOn $b 'byOs' @('Windows', 'Linux'))
    if ($dev) { $list = @($list + $dev | Select-Object -Unique) } elseif ($list -notcontains 'Windows' -and -not ($b.byOs -and $b.byOs.Windows -and [int]$b.byOs.Windows.reports -ge 5)) { $list = @('Windows') + $list }
    @('Windows', 'Linux' | Where-Object { $list -contains $_ })
}
function Get-RaceGpus($b, [string]$id) {
    $list = @(Get-RaceRunsOn $b 'byVendor' @('NVIDIA', 'AMD', 'Intel'))
    $dev = @(@(Get-Prop $b 'gpus' @()) | Where-Object { $_ -in 'NVIDIA', 'AMD', 'Intel' })
    $list += $(if ($dev) { $dev } elseif ($script:RaceGpuClaims[$id]) { $script:RaceGpuClaims[$id] })
    @('NVIDIA', 'AMD', 'Intel' | Where-Object { $list -contains $_ })
}

function Update-RaceCache([switch]$Force) {
    $c = Read-RaceCache
    $fresh = $c -and $c.fetchedAt -and ((Get-Date).ToUniversalTime() - ([datetime]$c.fetchedAt).ToUniversalTime()).TotalMinutes -lt $script:RaceMaxAgeMinutes
    if ($fresh -and -not $Force) { return $c }
    try {
        $r = Invoke-WebRequest -Uri 'https://portwatch-vi.xyz/data/community.json' -UseBasicParsing -TimeoutSec 25
        $j = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json
        $rows = foreach ($p in $j.builds.PSObject.Properties) {
            $b = $p.Value
            if ((Get-Prop $b 'status' '') -eq 'retired' -or [int](Get-Prop $b 'testers' 0) -lt 25 -or -not $b.lab) { continue }
            $fps = @(Get-Prop $b 'fpsRange' @())
            [pscustomobject]@{ id = $p.Name; name = [string](Get-Prop $b 'name' $p.Name); repo = [string](Get-Prop $b 'repo' '')
                score = [double]$b.lab.score; reached = [string](Get-Prop $b.lab 'reached' ''); testers = [int]$b.testers
                fpsLo = $(if ($fps.Count -ge 2) { [double]$fps[0] }); fpsHi = $(if ($fps.Count -ge 2) { [double]$fps[1] })
                systems = @(Get-RaceSystems $b $p.Name); gpus = @(Get-RaceGpus $b $p.Name) }
        }
        $ranked = @($rows | Sort-Object @{ e = 'score'; Descending = $true }, @{ e = 'testers'; Descending = $true })
        $new = [pscustomobject]@{ fetchedAt = (Get-Date).ToUniversalTime().ToString('o'); updated = [string]$j.updated
            totals = $j.totals; reference = [string](Get-Prop $j 'reference' ''); builds = @($ranked | Select-Object -First 20); error = '' }
        [IO.File]::WriteAllText($script:RaceCacheFile, ($new | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
        $new
    } catch {
        if ($c) { $c | Add-Member -Force error $_.Exception.Message; $c }
        else { [pscustomobject]@{ fetchedAt = $null; builds = @(); error = $_.Exception.Message } }
    }
}

# ---- In-game (F10) settings ----
# The layer keeps the F10 menu's settings in data\<title id>\settings.ini. The file describes itself: before
# each "key = value" line, a comment "; Name. What it does." and "; Values: a, b, c. Takes effect ...".
# The launcher builds its Settings tab from those comments, so new or renamed settings show up by themselves.
function Get-GameSettingsPath($build) {
    $data = Join-Path $build.folder 'data'
    if (-not (Test-Path $data)) { return $null }
    Get-ChildItem $data -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'settings.ini' } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}

function Read-GameSettings([string]$path) {
    $text = [IO.File]::ReadAllText($path)
    $section = ''; $block = New-Object Collections.Generic.List[string]
    foreach ($line in ($text -split "`r?`n")) {
        $t = $line.Trim()
        if ($t -eq '') { $block.Clear(); continue }
        if ($t -match '^\[(.+)\]$') { $section = $Matches[1]; $block.Clear(); continue }
        if ($t.StartsWith(';')) { $block.Add($t.TrimStart(';').Trim()); continue }
        if ($t -notmatch '^([A-Za-z0-9_]+)\s*=\s*(.*)$') { $block.Clear(); continue }
        $key = $Matches[1]; $value = $Matches[2].Trim()
        $desc = @($block | Where-Object { $_ -notmatch '^Values:' }) | Select-Object -Last 1
        $vline = @($block | Where-Object { $_ -match '^Values:' }) | Select-Object -Last 1
        $block.Clear()
        if (-not $vline) { continue }                       # no list of values: left as it is
        $vals = @(); $effect = ''; $envVar = ''
        if ($vline -match '^Values:\s*(.*?)\.\s+(Takes effect.*)$') { $list = $Matches[1]; $effect = $Matches[2] } else { $list = ($vline -replace '^Values:\s*', '').TrimEnd('.') }
        foreach ($v in ($list -split ',\s*')) {
            if ($v -match '^(-?\d+) to (-?\d+)$') { $vals += [int]$Matches[1]..[int]$Matches[2] | ForEach-Object { "$_" } } else { $vals += $v.Trim() }
        }
        if ($vals -notcontains $value) { $vals += $value }  # keep an unlisted current value selectable
        if ($effect -match '(LARP_[A-Z0-9_]+) wins over it') { $envVar = $Matches[1] }
        $effect = ($effect -replace '\s*LARP_[A-Z0-9_]+ wins over it\.?', '').Trim()
        $name = $key; $help = ''
        if ($desc -match '^(.+?\.)\s+(.*)$') { $name = $Matches[1].TrimEnd('.'); $help = $Matches[2] } elseif ($desc) { $name = $desc.TrimEnd('.') }
        [pscustomobject]@{ Section = $section; Key = $key; Name = $name; Help = $help; Values = $vals; Value = $value
            Effect = $effect; Restart = ($effect -match 'next start|on restart'); EnvVar = $envVar }
    }
}

# Writes new values for the given keys (hashtable key -> value), keeping every comment, the order, the
# encoding and the line endings. The file as it was is kept as settings.ini.launcher-backup.
function Save-GameSettings([string]$path, [hashtable]$changes) {
    $bytes = [IO.File]::ReadAllBytes($path)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $text = (New-Object Text.UTF8Encoding $false).GetString($bytes, $(if ($bom) { 3 } else { 0 }), $bytes.Length - $(if ($bom) { 3 } else { 0 }))
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = $text -split "`r?`n"
    $done = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^(\s*)([A-Za-z0-9_]+)(\s*=\s*)(.*)$' -and $changes.ContainsKey($Matches[2])) {
            $lines[$i] = $Matches[1] + $Matches[2] + $Matches[3] + $changes[$Matches[2]]; $done[$Matches[2]] = $true
        }
    }
    $missing = @($changes.Keys | Where-Object { -not $done[$_] })
    if ($missing) { throw "Not found in settings.ini: $($missing -join ', '). Nothing saved." }
    Copy-Item -LiteralPath $path -Destination "$path.launcher-backup" -Force
    $out = (New-Object Text.UTF8Encoding $bom).GetPreamble() + (New-Object Text.UTF8Encoding $false).GetBytes(($lines -join $nl))
    [IO.File]::WriteAllBytes($path, [byte[]]$out)
}

# ---- Sessions, play time and the crash explainer ----
# The play scripts add a line to <folder>\logs\sessions.csv when the game exits:
#   start,end,seconds,exit code,console,mods off
# ---- Crash reports: one zip with what a build's developers (or a friend helping) need, nothing personal ----
# Hides the Windows user name and profile folder, the PC's name, internet addresses and FasterMP invite codes.
function Protect-ReportText([string]$t) {
    if (-not $t) { return $t }
    if ($env:USERPROFILE) { $t = $t.Replace($env:USERPROFILE, '%USERPROFILE%').Replace($env:USERPROFILE.Replace('\', '/'), '%USERPROFILE%') }
    if ($env:USERNAME -and $env:USERNAME.Length -ge 3) { $t = [regex]::Replace($t, '(?i)(?<![A-Za-z0-9])' + [regex]::Escape($env:USERNAME) + '(?![A-Za-z0-9])', '<user>') }
    if ($env:COMPUTERNAME -and $env:COMPUTERNAME.Length -ge 3) { $t = [regex]::Replace($t, '(?i)\b' + [regex]::Escape($env:COMPUTERNAME) + '\b', '<pc>') }   # a 1-2 letter name would hit drive letters
    $t = [regex]::Replace($t, '\b(?!127\.0\.0\.1\b)(?!0\.0\.0\.0\b)(\d{1,3}\.){3}\d{1,3}\b', '<ip>')
    $t = [regex]::Replace($t, '\[?\b([0-9a-fA-F]{1,4}:){4,7}[0-9a-fA-F]{1,4}\b\]?', '<ip>')
    [regex]::Replace($t, '(?i)\bsixm-[0-9a-z]{4}-[0-9a-z]{4}-[0-9a-z]{4}\b', '<invite code>')
}
# The last $lines lines of a text file (read from its end, so a large log stays quick).
function Get-FileTail([string]$path, [int]$lines = 3000, [int]$maxBytes = 3MB) {
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        $take = [math]::Min($fs.Length, $maxBytes); [void]$fs.Seek(-$take, 'End')
        $buf = New-Object byte[] $take; $n = 0; while ($n -lt $take) { $r = $fs.Read($buf, $n, $take - $n); if ($r -le 0) { break }; $n += $r }
    } finally { $fs.Dispose() }
    $all = [Text.Encoding]::UTF8.GetString($buf, 0, $n) -split "`r?`n"
    if ($take -lt (Get-Item $path).Length) { $all = $all | Select-Object -Skip 1 }    # the first line may be cut
    ($all | Select-Object -Last $lines) -join "`r`n"
}
function Get-GpuSummary {
    $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    foreach ($k in Get-ChildItem $cls -ErrorAction SilentlyContinue | Where-Object PSChildName -match '^\d{4}$') {
        $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
        if (-not $p.DriverDesc) { continue }
        $gb = if ($p.'HardwareInformation.qwMemorySize') { '{0:0.#} GB' -f ([double]$p.'HardwareInformation.qwMemorySize' / 1GB) } else { 'memory unknown' }
        "$($p.DriverDesc), $gb, driver $($p.DriverVersion) ($($p.DriverDate))"
    }
}
# Makes <launcher>\crash-reports\<build> <time>.zip and returns its path.
function New-CrashReport($build) {
    $stamp = Get-Date -Format 'yyyy-MM-dd HHmmss'
    $safe = $build.name -replace '[\\/:*?"<>|]', ''
    $outDir = Join-Path $script:LauncherRoot 'crash-reports'
    New-Item -ItemType Directory -Force $outDir | Out-Null
    $stage = Join-Path ([IO.Path]::GetTempPath()) ('crash-report-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $stage | Out-Null
    $enc = New-Object Text.UTF8Encoding $false
    $put = { param($name, $text) $f = Join-Path $stage $name; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; [IO.File]::WriteAllText($f, (Protect-ReportText $text), $enc) }
    try {
        $runs = @(Get-Sessions $build)
        $last = $runs | Select-Object -Last 1
        $pr = if ($last) { Get-RunProblem $build $last }
        $s = New-Object Collections.Generic.List[string]
        $s.Add("CRASH REPORT: $($build.name)   (made $(Get-Date -Format 'yyyy-MM-dd HH:mm') by Dre's Launcher $(Get-LauncherVersion))")
        $s.Add(''); $s.Add('BUILD')
        $s.Add("  repository:  $(Get-Prop $build 'repo' '(none)')")
        $s.Add("  version:     $(try { Get-InstalledVersion $build } catch { 'unknown' })")
        $s.Add("  program:     $(Get-Prop $build 'exe' '?')   in $($build.folder)")
        $s.Add(''); $s.Add('LAST RUN')
        if ($last) {
            $code = [int64]$last.ExitCode; if ($code -lt 0) { $code += 4294967296L }
            $s.Add("  $($last.Start.ToString('yyyy-MM-dd HH:mm')) to $($last.End.ToString('HH:mm')) ($(Format-Duration $last.Seconds)), exit code 0x$('{0:X8}' -f [uint32]$code), console $($last.Console)$(if ($last.NoMods) { ', mods off' })")
            if ($pr) { $s.Add("  the launcher reads it as: $($pr.Title)"); $s.Add("  its advice: $($pr.Fix)") }
            elseif ($code -ne 0) { $s.Add('  the launcher does not recognise this exit code') }
            $s.Add('  earlier runs:')
            foreach ($r in ($runs | Select-Object -Last 6 | Select-Object -SkipLast 1)) { $c = [int64]$r.ExitCode; if ($c -lt 0) { $c += 4294967296L }; $s.Add("    $($r.Start.ToString('yyyy-MM-dd HH:mm'))  $(Format-Duration $r.Seconds)  exit 0x$('{0:X8}' -f [uint32]$c)") }
        } else { $s.Add('  no runs recorded (logs\sessions.csv)') }
        $s.Add(''); $s.Add('PC')
        try { $os = Get-CimInstance Win32_OperatingSystem; $s.Add("  $($os.Caption) $($os.Version), $([math]::Round($os.TotalVisibleMemorySize / 1MB)) GB RAM ($([math]::Round($os.FreePhysicalMemory / 1MB, 1)) GB free now)") } catch { }
        try { $s.Add("  CPU: $((Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim())") } catch { }
        foreach ($g in Get-GpuSummary) { $s.Add("  GPU: $g") }
        try {
            $cs = Get-CimInstance Win32_ComputerSystem
            $pf = if ($cs.AutomaticManagedPagefile) { 'system managed' } else { (@(Get-CimInstance Win32_PageFileSetting | ForEach-Object { "$($_.Name) $($_.InitialSize)-$($_.MaximumSize) MB" }) -join ', ') }
            $s.Add("  page file: $(if ($pf) { $pf } else { 'none' })")
        } catch { }
        try { $d = Get-PSDrive ($build.folder.Substring(0, 1)); $s.Add("  free on $($d.Name): $([math]::Round($d.Free / 1GB)) GB") } catch { }
        $s.Add(''); $s.Add('MODS')
        $mods = @(Get-ModList $build)
        if ($mods) { foreach ($m in $mods) { $s.Add("  [$(if ($m.Enabled) { 'on ' } else { 'off' })] $($m.Name)$(if ($m.Version) { " $($m.Version)" })  ($($m.Source))") } } else { $s.Add('  none') }
        # What Windows recorded about the program ending (Application Error names the module it crashed in).
        $exe = [IO.Path]::GetFileName((Get-Prop $build 'exe' 'vodka.exe'))
        $since = if ($last) { $last.Start.AddMinutes(-5) } else { (Get-Date).AddDays(-2) }
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000, 1001, 1002; StartTime = $since } -ErrorAction SilentlyContinue |
            Where-Object { $_.Message -match [regex]::Escape($exe) } | Select-Object -First 5)
        $s.Add(''); $s.Add('WINDOWS EVENT LOG')
        if ($ev) { foreach ($e in $ev) { $s.Add("  $($e.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))  event $($e.Id)"); foreach ($l in ($e.Message -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 12)) { $s.Add("    $($l.Trim())") } } }
        else { $s.Add("  nothing recorded for $exe since $($since.ToString('yyyy-MM-dd HH:mm'))") }
        $s.Add(''); $s.Add('FILES IN THIS REPORT')
        $files = New-Object Collections.Generic.List[string]

        $log = Join-Path $build.folder (Get-Prop $build 'log' 'logs\play.log')
        if (Test-Path $log) { & $put 'play.log' (Get-FileTail $log 4000); $files.Add('play.log: the last 4000 lines of the build''s log') }
        foreach ($n in 'crashes.log', 'crash.log') { $c = Join-Path $build.folder $n; if (Test-Path $c) { & $put $n (Get-FileTail $c 2000); $files.Add("${n}: the build's own crash log (last 2000 lines)") } }
        try { $set = Get-GameSettingsPath $build; if ($set -and (Test-Path $set)) { & $put 'settings.ini' ([IO.File]::ReadAllText($set)); $files.Add('settings.ini: the F10 settings') } } catch { }
        if (Test-Path (Join-Path (Get-ModRoots $build).On 'sixm.dll')) {
            $h = Join-Path (Get-ModRoots $build).On 'sixm-host.log'
            if (Test-Path $h) { & $put 'fastermp\sixm-host.log' (Get-FileTail $h 2000); $files.Add('fastermp\sixm-host.log: FasterMP''s loader (last 2000 lines)') }
            foreach ($f in Get-ChildItem (Join-Path $env:LOCALAPPDATA 'larp\logs') -Filter 'sixm-*' -File -ErrorAction SilentlyContinue) {
                & $put "fastermp\$($f.Name)" (Get-FileTail $f.FullName 1500); $files.Add("fastermp\$($f.Name)")
            }
        }
        foreach ($f in $files) { $s.Add("  $f") }
        $s.Add(''); $s.Add('Hidden in every file: the Windows user name and profile folder, the PC''s name, internet addresses and invite codes.')
        $s.Add('Not included: saves, and anything else from your PC.')
        & $put 'summary.txt' ($s -join "`r`n")
        $zip = Join-Path $outDir "$safe $stamp.zip"
        Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal -Force
        $zip
    } finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}

function Get-Sessions($build) {
    $f = Join-Path $build.folder 'logs\sessions.csv'
    if (-not (Test-Path $f)) { return }
    foreach ($l in Get-Content $f) {
        $p = $l.Split(',')
        if ($p.Count -lt 4) { continue }
        try {
            [pscustomobject]@{ Start = [datetime]$p[0]; End = [datetime]$p[1]; Seconds = [int]$p[2]; ExitCode = [int64]$p[3]
                Console = $(if ($p.Count -gt 4) { $p[4] } else { '' }); NoMods = ($p.Count -gt 5 -and $p[5] -eq '1') }
        } catch { }
    }
}

function Format-Duration([int64]$seconds) {
    $h = [math]::Floor($seconds / 3600); $m = [math]::Floor(($seconds % 3600) / 60)
    if ($h -gt 0) { "$h h $m min" } elseif ($m -gt 0) { "$m min" } else { "$seconds s" }
}

# The known cause and fix of a run that ended with an error, or $null (also for a normal exit or a
# failure the log doesn't explain: a wrong guess would send you the wrong way). Signs and fixes follow
# AmericasLauncher's RunProblems list (from the runners' own docs), worded for this setup.
function Get-RunProblem($build, $session) {
    if (-not $session -or $session.ExitCode -eq 0) { return $null }
    $code = [int64]$session.ExitCode; if ($code -lt 0) { $code += 4294967296L }
    $log = Join-Path $build.folder (Get-Prop $build 'log' 'logs\play.log')
    $signs = [ordered]@{
        'no table of the pieces'' functions' = 'UnknownGame'; 'no host copy of the texture' = 'NoHostCopy'; 'no replacement shaders' = 'MissingShaders'
        'host device: unsupported GPU' = 'UnsupportedGpu'; 'no usable D3D12 device' = 'UnsupportedGpu'; 'memory allocation of' = 'PageFile'
        'os error 1455' = 'PageFile'; 'SM 0x65' = 'AgilitySdk'; '0x887A0005' = 'DeviceLost'; '0x887A0006' = 'DeviceLost'; '0x887A0007' = 'DeviceLost'
        'DXGI_ERROR_DEVICE' = 'DeviceLost' }
    $sign = $null
    if ((Test-Path $log) -and (Get-Item $log).LastWriteTime -ge $session.Start.AddMinutes(-1)) {
        $hit = Select-String -Path $log -SimpleMatch -Pattern @($signs.Keys) | Select-Object -First 1
        if ($hit) { foreach ($k in $signs.Keys) { if ($hit.Line.IndexOf($k, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $sign = $signs[$k]; break } } }
    }
    $p = switch ($sign) {
        'UnknownGame'   { @('The build does not recognise the game file', 'Check that "game" in builds.json points at game_scarlett_master.exe from your own dump. A patched or different game version will not work.') }
        'NoHostCopy'    { @('The game ran on the wrong graphics card or ran out of video memory', 'Use Series S, close other programs that use the graphics card, and lower texture settings (texture_detail or tex_lod_scale_global in F10).') }
        'MissingShaders'{ @('Replacement shaders are missing', 'The build''s files are incomplete: update or reinstall it from the launcher (shader-replace must be next to the program).') }
        'UnsupportedGpu'{ @('This graphics card or driver is not supported', 'Update the graphics driver. The game needs mesh shaders and Shader Model 6.6 (RTX 20 / RX 6000 or newer).') }
        'PageFile'      { @('Windows ran out of memory', 'Set the page file to "System managed" (the game needs about 11 GB of it), restart Windows, and close browsers and other heavy programs before playing.') }
        'AgilitySdk'    { @('The Direct3D runtime is too old', 'Update Windows and the graphics driver.') }
        'DeviceLost'    { @('The graphics driver reset (device removed)', 'Click "NVIDIA fix" if the launcher shows it, use Series S, update the graphics driver, and remove any GPU overclock or undervolt.') }
    }
    if (-not $p) {
        $p = switch ($code) {
            { $_ -in 0x887A0005L, 0x887A0006L, 0x887A0007L } { @('The graphics driver reset (device removed)', 'Click "NVIDIA fix" if the launcher shows it, use Series S, update the graphics driver, and remove any GPU overclock or undervolt.') }
            0xC0000005L { @('The game crashed (access violation)', 'If this build has mods, turn them off in the Mods tab (or play the clean VODKA) and try again. Update the build, remove CPU/GPU overclocks and try Series S. If it keeps happening, the build''s crashes.log helps its developers.') }
            0xC0000409L { @('The build stopped itself (abort)', 'The last error lines of the log name the reason (More > Open log). Try Series S, turn off mods in the Mods tab, and update the build.') }
            0xC000001DL { @('The processor is missing an instruction the build uses', 'The build needs a CPU with AVX2.') }
            0xC0000135L { @('A Windows file the build needs is missing', 'Install the Microsoft Visual C++ 2015-2022 Redistributable (x64) from Microsoft, then start again.') }
            0xCFFFFFFFL { @('Windows closed the game because it stopped responding', 'The first start after an install or update translates shaders and can look frozen for 20+ minutes. Let it finish.') }
            0x80000003L { @('The game stopped itself (error 0x80000003L)', 'Check that your game files are complete, turn off mods in the Mods tab, try Series S, and update the build.') }
            default { $null }
        }
    }
    if (-not $p) { return $null }
    [pscustomobject]@{ Title = $p[0]; Fix = $p[1]; Code = ('0x{0:X8}' -f [uint32]$code); When = $session.End }
}
