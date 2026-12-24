DRE'S LAUNCHER
==============

One window for every build of the compatibility layer: play them, see when GitHub has a new
release, update with one click, and add new builds (forks) from any GitHub repository.

Start it with the "Dre's Launcher" shortcut on the desktop, or Launcher.cmd in this folder.


THE WINDOW
----------
Left (sidebar): your builds as cards. Under each name a dot and a short status:
  green "v0.8.1 · up to date", blue "update v0.9.0", amber "Not installed", green "Running".
  A yellow line under it flags things to look at: mod updates, "NVIDIA fix needed", or
  "Last run ended with an error".
  ↻ next to BUILDS checks GitHub for updates again (it also checks every time the launcher opens).
  At the bottom: "+ Add build from GitHub", "PortWatch" (opens portwatch-vi.xyz: ports, mods, news) and
  "Open launcher folder" (this folder).

Top card, for the selected build:
  Status pill, name, folder, GitHub repository and latest release.
  Series S / Series X   the console the game starts as. Remembered per build.
  Play                  starts the game (in a console window).
  Update to vX.Y.Z      shows up next to Play only when GitHub has a newer release (see UPDATING).
  NVIDIA fix            shows up only when the NVIDIA shader-heap setting is missing (asks for admin).
  More ▾                Open folder, Open log, Remove from list (keeps the files), and:
  Uninstall...          removes the build: saves copied into the save library first, shader cache
                        deleted, everything else in its folder and its desktop shortcuts to the Recycle Bin,
                        then off the list. Asks first and shows the sizes. Log: logs\uninstall-<build>.log

  On the right:
  PLAY TIME     total time played in this build, number of sessions, when and how long you last played.
                Each build's play script writes a line to logs\sessions.csv when the game closes, so it
                counts whether you start from the launcher or a desktop shortcut. Counting started on
                2026-12-20; earlier sessions aren't included.
  CURRENT SAVE  the last mission, how far through the story (%) and when it was saved, read from the
                save files themselves (read-only).

Red card under it (only after a run that ended with an error): what went wrong and what to do, for
known problems such as a graphics driver reset (device removed), Windows running out of memory,
missing shaders, an unsupported graphics card or a crash. It reads the exit code and the log of that
run. Unknown errors show no card rather than a guess. "Got it" hides it until the next problem.

Tabs:
  Release notes   the newest GitHub release's notes, so you can read them before updating
  Saves           load any save set into this build (see SAVES below)
  Settings        the in-game F10 settings of this build, changed before you start it (see SETTINGS)
  Mods            the build's mods (see MODS below). "Find mods" browses the PortWatch catalogue
                  (portwatch-vi.xyz): search, category, testers' "worked on vodka" counts, stars, latest
                  release. Install goes through the same checks as "+ Add from GitHub" (checksum, Defender).
                  PortWatch only lists mods; the launcher still doesn't vouch for any of them.

Ideas for the save reading (the save header layout), the crash explainer and the play time, and the
general layout, came from AmericasLauncher (github.com/isaac-btw/AmericasLauncher, GPL). Nothing of it
is run or downloaded; this launcher is its own PowerShell code.


UPDATING
--------
Updates are never installed by themselves. When one shows up:
  1. Close the game.
  2. Read the Release notes tab. Look for shaders rebuilding, settings renamed or moved, and NVIDIA
     steps.
  3. Click "Update to vX.Y.Z" and confirm. A separate window shows the progress:
       - downloads the release zip and checks it against the release's checksum file
       - scans it with Microsoft Defender
       - backs up the current program files, your saves/settings AND your mods to backup-v<old>\ in the build's folder
       - copies the new files in (never launchers or Setup.exe installers) and checks every one
       - never replaces or empties your own folders and files: mods, mods-disabled, data, cache, logs,
         bindings.ini, play-*/update-* scripts and backups. If a release ever ships one of these, only
         files you don't already have are added
       - fetches DLSS/FSR runtimes again if the build's runtime script changed
       - checks the NVIDIA shader-heap setting
     If any check fails it stops before changing anything and says why (in red).
  4. Press Enter to close that window. The list refreshes.

Going back: close the game, open the build's folder, and copy everything from backup-v<old>\ back
into the folder (replace when asked).


ADDING A BUILD FROM GITHUB
--------------------------
  1. Click "+ Add build from GitHub".
  2. Paste the repository: owner/name or its github.com link. Click "Look up".
     It shows the newest release and whether it has a checksum file.
  3. Check the download (pick the Windows .zip), the name, and the folder (must be new or empty;
     default D:\Games\<name>).
  4. "Copy saves from": pick a build to copy its saves into the new one (that build's folder is only
     read). Leave "(none)" to start fresh.
  5. Click Install and confirm.

The new build gets its own folder with its own saves, settings, shader cache and logs, so it
can't affect the others. A play-<name>.cmd is made in its folder, so it also runs without the launcher.

Things to know:
  - Only builds that ship a .zip can be added. Installers (Setup.exe) and auto-updating launchers
    in a release are never installed.
  - If a release has no checksum file, the launcher warns you and asks first. Defender still scans it.
  - Every install and update prints the program's SHA-256 and a virustotal.com link for a second
    opinion. A fork you don't know is worth checking there before you play.
  - The play script assumes a larp-style build (same command line as VODKA). It matches the graphics
    memory settings to the PC's card every time the game starts (the line "memory:" in its window says
    what it chose):
      under 8 GB      most relief (256 MB kept texture mips, 2000 MB streaming target) and a warning,
                      since VODKA needs 8 GB
      8 GB            the RTX 3070 tuning: 512 MB kept texture mips, 2500 MB streaming target
      10 GB and up    VODKA's own defaults (nothing set)
  - The first start of a new build translates shaders, which can take about 20 minutes.
  - If the list says "NVIDIA fix needed", click NVIDIA fix before playing, or the game can crash
    with 'device removed' (0x887A0005).


COMING FROM AMERICASLAUNCHER
  AmericasLauncher builds VODKA from source in its own folder, but keeps VODKA's saves, settings.ini and shader
  cache in one data folder: %LOCALAPPDATA%\larp, or the VODKA folder chosen in its settings. When Add build
  finds that folder and the repository is a VODKA, it offers "Use my AmericasLauncher VODKA saves, settings
  and shader cache" (on by default). The new build's data\ and cache\ then become links to that folder:
    - your progress, F10 settings and the shader cache carry straight over (no 20-minute shader rebuild),
    - nothing is copied or moved, and AmericasLauncher keeps working on the same progress,
    - play one launcher's VODKA at a time, and keep both on the same VODKA version if you switch back and forth
      (a newer VODKA can write saves an older one can't read),
    - mods are not shared: install them again in the build's Mods tab (FasterMP: Mods tab, from GitHub, traidy2222/FasterMP).
  Uninstalling the build removes only the links: the saves, settings and cache stay where AmericasLauncher
  keeps them (a copy of the saves also goes into the save library, as for every uninstall).
  Prefer a separate copy instead? Untick the box, then use "Import saves from a folder..." in the Saves tab.

SETTINGS (the F10 menu, before the game starts)
-----------------------------------------------
The Settings tab shows the same settings as the in-game F10 menu, read from the build's own
data\7952987A\settings.ini. VODKA and VODKA Modded each have their own.
  Main / Advanced     Main: picture, upscaler, frame rate, frame generation, effects, draw distance,
                      crowds and traffic. Advanced: the game's own quality settings whose effect on PC
                      VODKA hasn't verified (marked as such).
  Search              searches both groups by name or description.
  Only changed...     shows only settings not left at "default".
  "restart needed"    applies at the next start; everything else also changes live in F10.
  "not saved yet"     you changed it here; Save writes it (Save shows how many).
  Undo changes        puts back what's in the file. Open settings.ini opens it in Notepad.
"default" leaves the game's own value. Saving changes only the lines you changed and keeps every comment.
The file as it was before each save is kept as settings.ini.launcher-backup next to it.
While that build's game is running, saving here is off: use F10 in game (it saves by itself), and the
tab shows the new values when the file changes. If you switch builds with unsaved changes, it asks.
The list comes from the file's own descriptions, so new settings from VODKA updates show up by themselves.

UPDATING THE LAUNCHER
---------------------
The launcher checks its own GitHub releases at start and every 6 hours (version.txt is its version; it
shows next to the build count at the top left). When there is a newer one, an "Update launcher to vX"
button appears at the bottom left. Clicking it shows what's new, then the launcher closes and
lib\Update-Launcher.ps1:
  - downloads the release's zip and checks it against its SHA256SUMS.txt (no checksum, no update),
  - scans it with Microsoft Defender,
  - refuses it if it holds anything but the launcher's own files (Launcher.ps1, lib\, assets\, README...),
  - backs up the files it replaces to backups\launcher-<old version>\, copies the new ones in and checks
    each one (if anything fails, the backup goes back), and opens the launcher again.
It never touches builds.json, saves, scores, settings, logs, the AI model or any build's folder.
Log: logs\update-launcher.log.

HOME AND VIDEOS
---------------
The launcher opens on Home (the top entry in the sidebar; click a build to go to its page, Home to go back):
  - The time and date, and "Jump back in": the build you played last, with Play (it uses the console you
    last picked for that build).
  - Video of the day: the newest upload of Undocumented Behavior (youtube.com/@UndocumentedBehavior), with
    its title beside it. Click the picture to play it right here. It's YouTube's own player, so its buttons work as usual
    (sound, captions, quality, full screen; Esc leaves full screen). "Open on YouTube" opens it in your browser.
  - More videos: the channel's other recent uploads. Click one to show it in the big player.
  - The video pauses when you go to a build's page or start a game.
  - New uploads: the sidebar shows "2 new videos" under Home, and they get a NEW badge until you've seen them.
  - It checks YouTube when the launcher opens and every 6 hours while it's open (the ↻ above the list
    checks now). It reads the channel's public feed (no account or key) and keeps the last list in
    videos-cache.json, so the list also shows offline.
  - The player is Microsoft Edge WebView2, which is part of Windows. Its three Microsoft-signed files are in
    lib\webview2, the page it loads is lib\player\player.html, and its cookies/settings are in webview-data.
    Links in the player open in your normal browser.
  - To add a channel, add it to "channels" in builds.json (while the launcher is closed):
      "channels": [ { "name": "Undocumented Behavior", "id": "UCULaCe0k0Rjt_r0a2RtlbKA" }, { "name": "...", "id": "UC..." } ]
    The id is the channel's "UC..." id (on the channel page: Share channel > Copy channel ID).

FRIENDS (HOME)
--------------
The Friends card under the video shows who is playing now (green dot, "Playing VODKA", for how long) and who
played in the last two weeks ("Played VODKA Modded, 3 h ago"). You are marked (you).
  - It uses your Arcade name ("Playing as" in the Arcade). Until you set one you don't show up.
  - While a game runs, the launcher tells the shared board's service (see SHARED HIGH-SCORE BOARD) every
    minute: your name, the build's name in your launcher and that you're playing; when the game closes, that
    you stopped. Nothing else (no PC details, no save or mission). If the launcher is closed mid-game, you
    show as "Played" after 3 minutes.
  - Untick "Show friends what I'm playing" to stop sending and take your name off the card at once.
    Changing your name takes the old one off too.
  - The list refreshes every minute while Home is open (↻ refreshes now). It only appears when builds.json
    has the online board ("arcade").

CRASH REPORTS
-------------
When a run ends with an error, the red card on the build's page has "Make crash report" (any time: More >
Make crash report). It makes one zip in the launcher's crash-reports folder and shows it in Explorer, ready to
send to whoever is helping or to the build's developers. In it:
  - summary.txt: the build, its version and repository, the last runs and their exit codes with what the
    launcher makes of them, Windows, RAM, CPU, graphics card and driver, page file, free disk space, the mods
    (on or off), and what Windows' event log recorded about the program ending.
  - play.log (its last 4000 lines), the build's crashes.log if it has one, and settings.ini (the F10 settings).
  - With FasterMP installed: its sixm-host.log and its logs from %LOCALAPPDATA%\larp\logs.
Hidden in every file: your Windows user name and profile folder (shown as %USERPROFILE%), the PC's name,
internet addresses and invite codes. Saves are never included. Make it after the game closes.

PORTWATCH LEADERBOARD (HOME)
----------------------------
Home's right-hand card has two tabs: LEADERBOARD and MORE VIDEOS (the launcher remembers which you had open).
The leaderboard is PortWatch's "race": builds tested by the PortWatch Lab community, best score first
(retired builds and builds with under 25 testers left out, as on the site). Your builds are marked YOURS.
Each build shows its score, stage, testers and fps, and what it runs on, by PortWatch's own rules:
  - systems in green: Windows and/or Linux ("Linux only" when it is a Linux build),
  - card brands in grey: NVIDIA, AMD, Intel.
The link under each build opens its code: GitHub, another Git host, or Radicle. Right-click a build for
"Copy GitHub link" (or "Copy code link" for other hosts) and "Open in browser". Builds whose code is down say
"No code link on PortWatch". It refreshes every 10 minutes while Home is open (race-cache.json keeps the
last scores for 30 minutes); the refresh button asks PortWatch right away.

ARCADE (GAMES AND HIGH SCORES)
------------------------------
"Arcade" under Home in the sidebar has three small games, with a high-score board beside them.
  - Minesweeper: left click opens, right click flags, clicking a number whose flags are all placed opens
    around it. Easy / Medium / Hard; the first click is never a mine. Board: fastest clears per difficulty.
  - Snake: arrows or WASD, Space pauses. Relaxed / Normal / Fast, walls on or off. Board: most points
    (faster speeds score more per fruit).
  - Pong: against the computer, first to 7. Mouse, W/S or arrows. Board: biggest wins per difficulty.
  "Playing as" under the board is the name your scores go under (16 letters, digits, spaces, . - _).
  The board has two views:
    - Everyone: the shared board for everyone using Dre's Launcher, each player's best (top 10).
    - This PC: every round played here (scores.json keeps the best 50 of each board).
  Every finished round is saved here first, then sent to the shared board in the background. If it can't be
  reached, the score waits in scores.json and goes the next time the Arcade is open.
  Only the game, difficulty, your name and the score are sent.

SHARED HIGH-SCORE BOARD (ONLINE)
--------------------------------
The shared board is a small Cloudflare Worker with a D1 database, on Dre's free Cloudflare account:
  https://dres-arcade.dres-arcade.workers.dev   (builds.json: "arcade": { "online": ... })
It refuses unknown games and
difficulties, scores outside what the game allows, names with links, and more than 12 scores a minute
from one PC. Anyone can still send a believable fake score, so it is a board for friends, not a contest.
It keeps each sender's address only as a salted hash, for an hour, for that limit.
Remove "arcade" from builds.json to turn the shared board off (scores then stay on this PC).
Dre looks after the board. Ask Dre to remove a name or a score.
  Games pause when you leave the Arcade or press Play. They are plain pages in lib\games and run offline.

JOINING A SERVER (FASTERMP)
---------------------------
"Join server" in the sidebar shows once a build has FasterMP (Mods tab, from GitHub: traidy2222/FasterMP).
Click it and paste the invite code your friend sent (sixm-xxxx-xxxx-xxxx). The launcher remembers it
(launcher-state.json, this PC only), so next time it is already filled in.
  - Game not running: it starts your FasterMP build, and FasterMP joins the server by itself once
    the world is up (its own "join the last server at start"). If you turned that off in FasterMP's
    settings, click Join server again once you're in free roam.
  - Game already running (started from this launcher): it tells the game to join right away. You
    need to be in free roam, not a menu or story mode. A game started another way (a desktop
    shortcut) can't be told: the launcher copies  connect <code>  for you to paste into F9.
  - Only one game runs at a time, so close a build without FasterMP first.
  - After the first join, FasterMP rejoins the same server whenever the game starts, also from Play.
How it works: the launcher writes the code to FasterMP's last-server.txt
(%LOCALAPPDATA%\larp\mods-data\sixm) before starting the game, and games it starts read commands from
logs\game-control.txt (FasterMP's LARP_CONTROL file), where Join server adds  connect <code>.

QWEN4 TAB (LOCAL AI)
--------------------
Two tabs across the top: "Dre's Launcher" and "Qwen4-35B" (Ctrl+Tab switches). The Qwen4 tab is a chat with
the AI in ai\ (see ai\README.txt). It runs only on this PC; nothing you type leaves it.
  - The dot on the tab: grey = off, amber = loading, green = ready. "Start model" / "Stop model" in the chat.
    Sending a message while it's off starts it and sends your message once it's ready (1-2 minutes).
  - Enter sends, Shift+Enter is a new line. Paste a screenshot with Ctrl+V (or 📎) and ask about it.
  - "Think first" lets it reason before answering: better for hard questions, slower.
  - ☰ lists your chats (saved in ai\chats). Delete sends one to the Recycle Bin.
  - "⧉ Pop out chat" moves the chat into its own small window (📌 keeps it on top, ⤓ or ✕ puts it back).
  - Pressing Play stops the AI first: the game needs the graphics card's memory. Closing the launcher
    stops it too if the launcher started it.

MODS
----
Mods are .dll/.asi files in a build's "mods" folder; the game loads them when it starts. They run their
own code on your PC with access to your files, so add only mods from people you trust.

The Mods tab lists every mod of the selected build:
  On       on = in mods\ (loads), off = moved to mods-disabled\ (doesn't load)
  Version  the GitHub release tag, or the file's date for a mod added from a file
  Source   GitHub: owner/name, File, or Manual (a file you copied into mods\ yourself)
  Status   "update: vX" when its GitHub repository has a newer release

Buttons:
  + Add from GitHub   paste the mod's repository (owner/name or link). The launcher picks the release's
                      .asi/.dll, or else its 64-bit .zip, and asks you first. The download is checked
                      against the release's checksum file or GitHub's own SHA-256 of the file (if neither
                      exists you are warned and asked), scanned with Defender, then copied into mods\.
  + Add file          a .asi, .dll or .zip you downloaded yourself. Scanned with Defender first.
                      (.7z/.rar: unpack it and add the .asi/.dll inside.)
  Turn off / Turn on  moves the mod between mods\ and mods-disabled\. Close the game first.
  Update              installs the newer GitHub release; the old version goes to backup-mods\ in the
                      build's folder (copy it back into mods\ to undo).
  Remove              sends the mod's files to the Recycle Bin.
  Open mods folder    opens mods\ in Explorer.

Every install prints the SHA-256 of each .dll/.asi with a virustotal.com link for a second opinion.
The builds list shows "N mod update(s)" next to a build when its mods have updates.

Notes:
  - A zip is unpacked into mods\: a "mods" folder inside it, or a single top folder, is unwrapped first.
  - A mod is refused if one of its files would replace a file of another mod (nothing changes).
  - Mods meant to sit right next to vodka.exe instead of in mods\ (proxy DLLs like winmm.dll or
    dinput8.dll loaders, ViceHook) and VISE plugins/scripts aren't managed here; install those by hand
    as their instructions say. The Mods tab still lists anything in mods\.
  - Mods that change the game's own files in D:\GTA VI aren't supported; the builds only read that folder.


SAVES
-----
Every build has its own saves (data\<game id>\saves and \storage in its folder). The Saves tab lets
you choose which saves each build uses.

The top line shows the selected build's saves now: last mission, story %, when it was saved and the
number of save slots. The list shows every save set you can load into it, with its mission and story %:
  Another build       that build's current saves, as they are right now
  Copy (of <build>)   a copy in the save library (the launcher's saves folder), made by you or automatically

Buttons:
  Load into this build          makes the selected set this build's saves. First, this build's current
                                saves are copied into the library ("<build> before loading ..."), so you
                                can always undo by loading that copy back. Every file is checked after
                                copying. Close the game first.
  Save a copy of current saves  copies the selected build's saves into the library under a name you
                                choose (handy before a hard mission, or to keep a playthrough).
  Import saves from a folder... brings in saves from outside the launcher: pick the folder of another build
                                (the one with its .exe), its data folder, or a backup. The launcher finds the
                                game's saves in it (data\<title id>\saves, up to 5 folders deep), shows their
                                mission and story %, and copies them into the library. That folder is only
                                read. Then select the copy and click "Load into this build".
                                Builds that keep their saves somewhere else show "No saves found".
  Delete copy                   sends a library copy to the Recycle Bin. Builds' current saves never change.
  Open save library             opens the library folder.
  Keep this build's in-game     on (default): the build keeps its own in-game settings profile when you
  settings                      load; only the game progress changes. Off: settings come with the save too.
                                The layer's own settings.ini (F10 menu) is never touched either way.

The automatic copies add up over time (about 1-2 MB each); delete old ones with Delete copy.


FILES HERE
----------
  Launcher.ps1          the window
  Launcher.cmd          starts it (the desktop shortcut does the same)
  builds.json           the list of builds; safe to edit by hand while the launcher is closed
  lib\Update-Build.ps1  installs/updates one build (the launcher runs it in its own window)
  lib\Install-Mod.ps1   installs/updates one mod (the launcher runs it in its own window)
  lib\Uninstall-Build.ps1  uninstalls one build (the launcher runs it in its own window)
  assets\garden.jpg     the top card's background (from your desktop). Swap in any .jpg with the same name.
  saves\                the save library (copies of save sets, each with an info.json)
  lib\Common.ps1        shared helpers
  lib\play-template.ps1 the play script new builds get
  logs\                 a log of every install/update: update-<build>.log, mod-<build>.log
  launcher-state.json   small things it remembers: console per build, crash cards you closed, videos seen
  videos-cache.json     the last video list fetched from YouTube
  race-cache.json     PortWatch's leaderboard, last fetched scores (Arcade)
  scores.json         the Arcade's high scores
  version.txt         the launcher's version
  backups\            old launcher files kept by launcher updates
  crash-reports\      zips made by "Make crash report" (safe to delete)
  lib\games\          the Arcade's games (Minesweeper, Snake, Pong)
  webview-data          the video player's browser data (safe to delete while the launcher is closed)
  lib\webview2, lib\player   the video player (see HOME AND VIDEOS)
  lib\Ai.ps1, ai\        the Qwen4 tab and the local AI (see QWEN4 TAB)

builds.json fields, per build:
  name, repo (owner/name), folder, asset (zip name), sums (checksum file name), exe (program),
  play / playSeriesX (start file in the folder, with arguments), log, readOnly (true = play only),
  modsDir (mods folder inside the build's folder, default mods), mods (mods added through the launcher:
  name, repo, asset, tag, files)
