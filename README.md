# gaming

**gaming** is a game launcher for Windows. It brings your games from **Steam**, **Epic Games**, **Riot** (League of Legends / Teamfight Tactics and others), **PSP** (through PPSSPP) and your own **manually added** games into one list, sorted by playtime (most played first). You can open that list from a terminal or from a small **system tray** app, pick a game and it starts.

The goal is to get into a game as quickly as possible using legitimate means: known game executables, skipping publisher launchers, and silent Steam / Epic / Riot starts. This is **not** a DRM bypass or a crack.

The terminal interface works in **Hyper, CMD, PowerShell** and other terminals that use PATH.

> **Language note:** the app's user interface (tray menus, list window, dialogs, terminal list) is currently in **Turkish**. This README quotes each Turkish label and gives its English meaning, for example **Ekle** (Add).

## Features

- One list for Steam, Epic, Riot, PSP and manual games, sorted by playtime.
- **Tray app** that starts with Windows and waits in the notification area, with no console window.
- Dark game list window with search, keyboard navigation and double-click to launch.
- **Number search:** type a number in the search box to jump to that entry.
- **Add game** dialog with a file picker or a typed/pasted path.
- **Remove / hide** games from the list, with confirmation, and a way to restore hidden games.
- Fast, non-blocking launching: games start in the background, the window does not freeze.
- Launcher windows (Steam, Epic, Riot Client, Rockstar, EA, Ubisoft) are hidden where possible; the game window stays visible.
- Epic titles Red Dead Redemption 2 and GTA V use the silent Epic launch URI.
- Riot Client is pre-warmed in the background when a Riot game is installed.
- PSP games open in PPSSPP in fullscreen.
- Playtime tracking for Epic, Riot, PSP and manual games (Steam playtime is read from Steam's own records).
- Command-line interface: `gaming`, `gaming --add`, `gaming --remove`, `gaming --direct`, `gaming --hidden`, `gaming --unhide`.

## Requirements

- **Windows** (Windows 10 or Windows 11).
- **Windows PowerShell 5.1** (built into Windows) or PowerShell 7 (`pwsh`). The scripts are written for PowerShell 5.1 compatibility.
- No administrator rights are needed.
- The games and launchers you want to use (Steam, Epic, Riot, PPSSPP) must be installed; `gaming` only detects them.

## Install

1. Download `gaming-v6.1.zip` from the [Releases](https://github.com/reis622/gaming/releases) page and extract it to a folder.
2. Double-click **`install.bat`**. It runs `install.ps1` for you (it uses `pwsh` if available, otherwise Windows PowerShell).

Alternatively, run the installer yourself from PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

If you do not want the tray app, add `-NoTray`: `install.ps1 -NoTray`.

The installer does the following (no administrator rights):

1. Creates `%USERPROFILE%\bin` if it does not exist.
2. Copies `gaming.ps1` there.
3. Writes the wrapper `gaming.cmd` into the same folder. The wrapper uses `pwsh` if available, otherwise `powershell`:

   `powershell -NoProfile -ExecutionPolicy Bypass -File gaming.ps1 %*`

4. Adds `%USERPROFILE%\bin` to your **user PATH** (`HKCU\Environment`). If it is already there, it is not added again.
5. Copies `gaming-icon.ico` to the same folder.
6. Sets up the **tray app**: writes `gaming-tray.vbs`, adds the `gaming-tray` entry under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` (so it starts with Windows) and starts the tray right away.

Then open a **new terminal** and type:

```text
gaming
```

Terminals that were already open may not see the updated PATH yet.

To update an installed copy, just run the installer again. The scripts are copied to `%USERPROFILE%\bin` again (a running tray is closed first, then restarted); the PATH entry is not duplicated, and your game list and playtime records (`%APPDATA%\gaming`) are kept.

## Tray app

When Windows starts, `gaming` waits in the notification area (system tray) at the bottom right, **without opening a console window**.

- **Left-click** opens the dark game list. At the top there is a search box (**Ara…** = Search…). Below it are the columns **#**, **Oyun** (Game), **Kaynak** (Source) and **Süre** (Playtime). The selected row is marked with ▶, and running games are marked `● açık` (running).
  - **Enter** launches the selected game (the list hides, the tray keeps running). **Esc** hides the list. ↑ ↓ move the selection, typing filters the list, and double-click also launches.
  - **Number search:** if you type a number, for example `2`, game **#2 of the full, unfiltered list** moves to the top and is selected, so Enter launches it immediately. Games whose names contain those digits follow it. A number that is not in the list (for example `99`) is treated as a normal name search. The **#** column always shows the position in the full list.
  - At the bottom there are the buttons **Ekle** (Add), **Yenile** (Refresh), **Sil** (Remove) and **Kapat** (Close).
  - **Removing:** use the **Sil** button, the **Delete** key (when there is no text to delete in the search box), or right-click a row and choose **Sil** (the row menu also has **Başlat** = Launch). You are asked first: **"<name> listeden silinsin mi?"** (Remove <name> from the list?). A manually added game is removed from `config.json` (same as `--remove`). Automatically detected games (Steam / Epic / Riot / PSP) would come back on refresh, so they are stored in `%APPDATA%\gaming\hidden.json` and hidden. **Game files are never deleted.**
  - **Restoring hidden games:** in the tray menu choose **Gizlenenleri göster…** (Show hidden…), select the games and click **Geri getir** (Restore). From the command line use `gaming --hidden` and `gaming --unhide <number|name|all>`.
- **Right-click menu of the tray icon:** **Oyun listesini aç** (Open game list) · **Ekle…** (Add…) · **Gizlenenleri göster…** (Show hidden…) · **Windows ile başlat** (Start with Windows, checked = on) · **Çıkış** (Exit). To refresh the list, use the **Yenile** button inside the list window.
- **Ekle…** opens the **Oyun ekle** (Add game) window. Type or paste a path into the **Dosya yolu** (File path) box, or click **Gözat…** (Browse…) to use the Windows file picker (`*.exe; *.lnk; *.iso; *.cso; *.chd`). The optional **Oyun adı (isteğe bağlı)** (Game name) is taken from the file name if left empty. While you type a path, the window shows **✓ Dosya bulundu** (File found) or **✗ Yol bulunamadı** (Path not found). The same rules as `gaming --add` apply (the same name or the same path is not added twice).
- Only **one copy** of the tray app runs at a time; starting it again brings the existing tray's list to the front.
- Launching uses the same logic as the terminal version: the silent Epic URI for RDR2 / GTA V, Riot pre-warm and direct launch, PPSSPP `--fullscreen`, launcher skipping and hiding, and playtime tracking. Loading the list and launching a game run **in the background**, so the window does not freeze. If something fails, a notification balloon appears; details go to `%APPDATA%\gaming\tray.log`.
- When the tray starts, if a Riot game is installed and the Riot Client is not already running, the client is pre-warmed hidden.

**Icon and taskbar:** the window icon is `gaming-icon.ico`. The tray icon is loaded at the small size the system asks for (16 / 20 / 24 px), so it is not scaled down. At tray start, before any window is created, the process identity is set to `reis622.gaming`, and each window gets that identity, a relaunch icon and large/small window icons. The aim is that the taskbar shows the gaming icon instead of the PowerShell icon. This can depend on the Windows version; the real result needs to be checked on a real machine.

To start the tray by hand without a console: `wscript //B //Nologo "%USERPROFILE%\bin\gaming-tray.vbs"`. To run it visibly in a terminal: `gaming --tray`.

Start with Windows can be switched on and off from the tray menu; turning it off only removes the `HKCU ... Run\gaming-tray` entry.

## Command line

```text
gaming                         Opens the game list; launch by number or name
gaming --add "C:\Games\game.exe"
                               Adds a game manually
gaming --add "C:\Games\game.exe" --name "Game Name"
gaming --add "D:\PSP\Game.iso" Adds a PSP image (opened with PPSSPP)
gaming --add C:\Games\Ghostrunner 2\Ghostrunner2.exe
                               Unquoted paths with spaces work too
gaming --tray                  Runs the tray app in this window
gaming --remove "Game Name"    Removes a manually added game
gaming --remove 3              Removes the manually added game at number 3
gaming --direct "Game" "C:\Games\game.exe"
                               Saves a direct executable for a game (Steam / Epic / Riot / manual)
gaming --hidden                Lists games hidden from the list
gaming --unhide <number|name|all>
                               Restores hidden games
gaming --help
```

The `--add` path must exist and its extension must be **.exe**, **.lnk**, **.bat**, or a PSP image **.iso**, **.cso** (or **.chd**). `.iso` / `.cso` / `.chd` files are opened with PPSSPP; their default name comes from the file name (underscores become spaces). Without `--name`, the name is derived from the executable's file name (or from the parent folder if the file name is generic, for example `Game.exe` or `Launcher.exe`).

**Paths with spaces:** `--add` joins the pieces up to the next option that starts with `--`, so `gaming --add C:\Games\Ghostrunner 2\Ghostrunner2.exe` now works without quotes. A quoted path (`"C:\Games\Ghostrunner 2\Ghostrunner2.exe"`) works as before. The `--name` value is joined the same way. The pieces are tried from longest to shortest, and the first existing file is used.

`--remove` only removes **manually added** games. Automatically detected entries (Steam / Epic / Riot / PSP) disappear when they are removed from the store, the client or PPSSPP's recent list; to hide one from `gaming`, use the tray's remove action or the hidden list described above.

In the list you can pick a game by number or name. A partial name such as `gaming rdr` can also be used to filter or launch directly. After a game is launched the list **does not close**; running games are marked `● açık`. You exit only with **q** or **Esc**.

## Terminal list and keys

The list opens on an alternate terminal screen (your previous terminal content comes back when you exit). The selected row starts with **▶**, is shifted slightly to the right and gets a light highlight.

- **↑ / ↓** (or PageUp / PageDown, Home / End): move the selection
- **Enter:** launches the selected game, shows progress, then returns to the list
- **Typing to filter:** filters by name instantly; the filter text is shown at the top next to `Ara:` (Search:)
- **Number + Enter:** launches that number in the list
- **D** or **Tab:** shows the executables in that game's install folder; you can save one, or reset the saved choice with **0**
- **q** (when the filter is empty) or **Esc:** exits (Ctrl+C also restores the screen)

The key hints at the bottom are shown in Turkish on one line. In a terminal where `[Console]::ReadKey` does not work, the classic typing mode is used.

## Launch behaviour

The default goal is to reach the game **without getting stuck in a launcher**. The shortest *legitimate* route is tried, in this order:

1. A direct executable you saved (`--direct` or D in the list)
2. A known game executable (for example `Binaries\Win32\BatmanAC.exe` for Batman Arkham City, Asylum / Knight, some Bethesda and similar launcher-based games)
3. A heuristic: if the folder has a launcher such as `*Launcher*.exe` and a clear main game executable, the main executable
4. Otherwise the store route: silent Steam, Epic with `silent=true`, the official Riot launch arguments, or the manually added file

This is not a DRM bypass or a crack. Protected games may still need their official client; in that case the normal route is used. Many Steam games relaunch themselves through Steam even when started from the executable; this is expected and not a problem. When a Steam game is started directly and Steam is closed, `steam.exe -silent` is started for authentication.

- **Steam:** if no direct executable is found and Steam is closed, `steam.exe -silent` from the registry is run, then `steam://rungameid/<id>` is called. If Steam is already running, only the URI is used.
- **Epic:** if there is no direct executable, `silent=true` is kept in the launch URI.
- **Riot:** `RiotClientServices.exe --launch-product=<product> --launch-patchline=live --allow-direct-launch` (the path comes from `rc_live` or `rc_default` in `RiotClientInstalls.json`). `--headless` and `--allow-multiple-clients` are not used.
  - **Pre-warm:** when `gaming` starts, if a Riot game is installed and `RiotClientServices` is not already running, the Riot Client is started hidden in advance (its windows are hidden for about 30 s; only `RiotClient*` processes, never the lobby or the game). If there is no Riot game or the client is already open, nothing is done.
  - **Direct launch:** if the client is already running (for example after pre-warm), the arguments are sent once, without waiting.
  - **Resending:** if the game process does not appear, the progress screen resends the arguments at short intervals (at most twice: about 3 s after the client window is ready, no later than about 6 s; then about 10 s). Resending adds no wait. The first launch with a closed client does not block either; the list moves to the progress screen immediately. In the non-interactive (classic) mode it waits up to 15 s for a closed client and resends once.
  - If the League of Legends or Teamfight Tactics process does not appear in time, the tool reminds you that **"Stay signed in"** should be enabled in the Riot Client; if the session is closed, only the Riot Client opens.
  - League of Legends, Teamfight Tactics, VALORANT, Legends of Runeterra and 2XKO are found automatically if installed. The source column says **Riot**. If Riot is not installed, the list is not affected.
- **Teamfight Tactics** is not a separate installation; it is part of the LoL client. It appears as its own row **Teamfight Tactics** and starts the same `league_of_legends` product (there is no TFT-specific Riot product id).
- **Manually added** games: if the path is a launcher, the main executable is preferred; otherwise the saved `.exe` / `.lnk` / `.bat` is opened.

Launchers (Steam, Epic, Riot Client, Rockstar Launcher, EA, Ubisoft and similar) **should not be visible**: they may run in the background, but their windows are hidden. Hiding scans the **process tree** of known launcher processes (including helper processes) and their top-level windows (including Chrome/CEF windows), refreshed about every 250 ms. The game's own window is not hidden (for example `RDR2.exe`, `BatmanAC.exe`). The LoL lobby (`LeagueClient`, `LeagueClientUx`) counts as the lobby and is **not hidden**. Epic or Rockstar windows that reappear after the game closes are hidden or minimized once more in the background while the list is open.

**Epic / Rockstar (RDR2, GTA V):** Red Dead Redemption 2 and GTA V installed through Epic are launched only with Epic's `silent=true` launch URI. No separate Rockstar Launcher (`Launcher.exe`) is started (it opened the Rockstar "Sign In" window). `RDR2.exe` / `GTA5.exe` are never run on their own. Epic and Rockstar launcher windows are still hidden.

Epic may show its own window again after the game ends. To reduce this permanently, enable **"Minimize to system tray"** in the Epic Games Launcher settings, so the client stays in the tray instead of coming to the front as a full window.

After you pick a game, progress is shown in the terminal (for example `▸ Launcher gizli başlatılıyor…` = launcher starting hidden, `▸ Oyun yükleniyor… 12 sn` = game loading, 12 s, `✔ Oyun açıldı` = game started). If the process does not appear, a timeout message is shown; press Esc to return to the list. Playtime tracking continues in the background.

Some games **do not start** without Steam, Epic, Riot or the publisher's launcher. The tool does not remove protections; this is not a DRM bypass.

## PSP (PPSSPP)

The **PSP** source appears in the list if PPSSPP is installed. If PPSSPP is not installed, the list is not affected.

- **PPSSPP location:** the registry (App Paths / Uninstall), `PATH` and common folders (`Program Files\PPSSPP`, `%LOCALAPPDATA%\Programs\PPSSPP`, `C:\PPSSPP` …). `PPSSPPWindows64.exe` is preferred, otherwise `PPSSPPWindows.exe`.
- **Games:** the `[Recent]` list in `ppsspp.ini` (`Documents\PPSSPP\PSP\SYSTEM\ppsspp.ini`, or `memstick\PSP\SYSTEM\ppsspp.ini` in a portable install) and the `.iso`, `.cso`, `.chd` files in the folder given by `CurrentDirectory` in the ini. Missing files are skipped; the same image appears once.
- **Launch:** `PPSSPPWindows64.exe --fullscreen "<iso>"`. Whether it is running (`● açık`) is detected from the image path on PPSSPP's command line; a game opened manually from inside PPSSPP may not be marked.
- **Playtime:** like Epic / Riot, a background tracker watches the PPSSPP process.
- `.iso` / `.cso` files added with `gaming --add` are also opened with PPSSPP; if the same file was also found automatically, the manually added entry is shown.

## Sorting and playtime

The list is sorted from **most played** to least. If playtime is missing or equal, the order is **by name** (A–Z). Playtime is shown next to the game in hours: `42 sa` (42 h). Times under one hour use the form `35 dk` (35 min).

- **Steam:** playtime is read from the `Software\Valve\Steam\apps\<appid>\Playtime` field (minutes) in `userdata\<id>\config\localconfig.vdf`. If there are several Steam users, the **most recently used** account (newest file) is taken.
- **Epic, Riot and manually added** games have no local playtime record ready to use. When `gaming` launches a game, a hidden, separate PowerShell process watches the game's executable / process name **without blocking the terminal** and adds the elapsed time when it exits. For Riot, game processes such as `LeagueClient.exe` and `VALORANT.exe` are watched (not `RiotClientServices`). TFT and LoL share the same LoL process; the time is recorded for whichever one was launched from the list.

Steam playtime comes from the official client records. Adding the same Steam session again from our tracker would count it twice, so Steam's record is used when it exists. If Steam has not written it yet, or the game was started through the direct executable, the tracked time is used as a fallback.

Launching is kept fast on purpose: library scanning is cached, the playtime tracker runs in the background, and tracking does not stop when the list closes.

## Data location

Installed files are in `%USERPROFILE%\bin` (`gaming.ps1`, `gaming.cmd`, `gaming-tray.vbs`, `gaming-icon.ico`, `install-gaming.ps1`, `uninstall-gaming.ps1`).

Game data is **not stored next to the script**, but here:

```text
%APPDATA%\gaming\
  config.json      Manually added games and --direct records
  playtime.json    Tracked playtime (Epic / Riot / manual; Steam fallback)
  cache.json       Steam / Epic / Riot discovery cache
  hidden.json      Automatically detected games hidden from the list; restore with --unhide or from the tray
  tray.log         Error/event log of the tray app (reset when it exceeds 200 KB)
```

That is `%APPDATA%\gaming` (for example `C:\Users\<user>\AppData\Roaming\gaming`).

## Uninstall

From the extracted folder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

To also delete the game list and playtime records:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1 -Purge
```

After installation there are also copies under `%USERPROFILE%\bin`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $env:USERPROFILE\bin\uninstall-gaming.ps1
```

Uninstalling first **closes the tray**, removes the `HKCU ... Run\gaming-tray` entry, then deletes `gaming.ps1`, `gaming.cmd`, `gaming-tray.vbs` and `gaming-icon.ico`. If `%USERPROFILE%\bin` is then empty, the folder and the PATH entry are removed too; if the folder contains other tools, PATH is left alone. Without `-Purge`, `%APPDATA%\gaming` is kept.

## Icon credit

Icon: Leonid Tsvetkov (CC Attribution) — https://www.figma.com/@Leonid

## Testing status

**This project has not been tested on real Windows hardware yet.**

- **Automatically tested on Linux (pwsh 7):** script syntax, the existing test fixtures, argument joining (`--add` / `--name`), manual add and remove rules, the hide/restore list (`hidden.json`, `--hidden`, `--unhide`), number search ordering, the `.vbs` and Run-entry texts, the background job (runspace) helpers, the icon file sizes and pixel layout, and **compiling** (not running) the taskbar-identity C# code.
- **Not tested on Windows:** the tray icon, the WinForms windows (the Sil / Remove button, the Delete key, the row right-click menu, the hidden-games window), the file picker, registry writing, install/uninstall, autostart, and the taskbar icon/identity. These parts were written and reviewed by reading the code, but were not run and verified in this environment. If something goes wrong, look at `%APPDATA%\gaming\tray.log`.
