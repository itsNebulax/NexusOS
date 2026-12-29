# Changelog

## v0.9 Alpha (2026-12-29), towards 1.0 as a daily desktop

It stays 0.9 until restart, sleep and two screens have been tested.

Fixed
- A Rainmeter of your own is no longer taken over or closed; NexusOS asks you to close it first.
- Stop, upgrade and uninstall leave your own GlazeWM and Zebar running.
- Exit with the Hub open no longer brings NexusOS back.
- Your wallpaper is restored when its path has non-English characters.
- Title bars are only given back when borderless mode was on.
- Running the installer from the installed folder no longer stops NexusOS and then fails.
- Every installed app has its real icon in search and on pins, and open windows use their own icon in the dock.
- Clicking a minimized app's dock icon now brings it back.

New
- The top bar and dock hide while the focused window covers the whole screen (fullscreen or maximized).
- The desktop wallpaper follows the theme's colors while NexusOS runs; your own picture returns on exit. A wallpaper
  you choose for a workspace still wins.
- If the NexusOS process dies, the bar starts it again; it was back in 34 seconds, with the desktop repaired first.
- Show taskbar (quick panel): reaches the tray icons while NexusOS runs, and hides it again.
- New windows split the longer side of the focused one (off switch in the Hub, Desktop page).
- "Always float" in a dock icon's right-click menu, for apps that should never be tiled.
- Saver: auto (no launcher fade on battery or when the processor is busy), on (also hides the
  desktop widgets) or off. NexusOS only changes itself; Windows' power settings are left alone. Its effect on
  battery life has not been measured.
- Gaming mode button, battery level and the latest three notifications in the quick panel. Reading them costs
  about 5 MB, kept after the panel is first opened.
- Memory is noted in the log every 10 minutes, and the log of the previous run is kept.

Changed
- The bar and dock talk to the window manager over its local connection instead of starting a program each time.
- The Hub's Performance page shows its first figures in 2.5 s (was about 10 s).
- A hidden Windows taskbar is hidden again when Explorer builds a new one, and after sleep.
- The key for workspace 9, which does not exist, is no longer registered.
- startup.ps1 starts balanced mode (it is still not installed).

Measured on the Latitude 7280: idle 106 MB private bytes (target 100) and 0.56 % CPU over 120 s; about 118 MB after
the quick panel has been opened. Search: median 99 and 148 ms over two rounds of ten, slowest 216 (target 150; v0.8 had
a median of 82 in one comparison). Bar on screen 8.5 s after start (12.9 s for v0.8 in the same run). Hub pages
8 to 309 ms; the Hub itself opens in 1.2 s the first time (target 1 s). Ten Hub openings: 133 to 139 MB.

Not built: new window or workspace animations, and customizing the top bar beyond workspace names and icons.

Not tested: restart, sleep and wake, a real Explorer restart (only its "new taskbar" message), a real window-manager
crash, two screens (the Titan Army monitor was not connected).

## v0.8 Alpha (2026-12-29)

Memory
- NexusOS now runs in Windows' 32-bit PowerShell. Idle: 104 MB private bytes, all processes (138 to 144 in v0.7).
  131 MB with the Hub open, 116 MB 45 seconds after closing it, 138 MB after using search, the Hub pages and a file
  dialog (167 in v0.7).
- The search launcher stays loaded; it opened in 78 to 152 ms over six tries.
- Tried and dropped: an extra clean-up after the Hub or quick panel closes, and unloading file search when idle.
  Neither freed more than 2 MB.

Release
- The package ships a default window-manager config, not yours, and only the eight built-in themes.
- The default terminal shortcut opens PowerShell, so it also works on a PC without Git.
- Building the package fails if a listed file is missing, or if the zip names this PC, its user or an e-mail address.
- Stop NexusOS and the emergency keys bring the taskbar back first (about 4.5 s; the bar's power button 0.4 s).

Known issues: the first figures on the Hub's Performance page take about 10 seconds. The rest as in v0.7.

## v0.7 Alpha (2026-12-29)

New
- Quick settings panel on the bar (or type "quick" in the launcher): volume, mute, brightness, network, themes,
  clear clipboard history, links to Windows' Wi-Fi, Bluetooth, display, power and notification pages.
- Setup window at the first start: emergency exit keys, theme, automatic theme, clipboard history (unticked).
- Back up and restore your configuration (Hub, Desktop page): one data file with settings, themes, widgets,
  plugins, shortcut keys and widget positions. Restoring saves the current state to backups\ first.
- Clipboard history forgets each copy after 10, 30 (default), 60 or 240 minutes, and can be cleared from the Hub,
  the quick panel or the launcher.
- The launcher and quick panel open on the screen you are working on; a second screen's bar shows that screen's
  workspace.

Fixed
- Widgets dragged on the desktop were never saved while running, so a Rainmeter crash lost the move.
- The bar was redrawn once for every event of a workspace switch.
- The launcher stayed centred for the old screen size after a resolution change.
- The dock's right-click menu was misplaced with display scaling above 100 % (not yet checked at 125 or 150 %).
- The installer now asks winget for GlazeWM 3.10.1, the version tested.

Memory: idle 138 to 144 MB private bytes over two runs (135 MB in v0.6), about 167 MB after using the Hub and its
file dialogs. The 100 MB goal was not met. By startup stage, the NexusOS process is 52 MB when PowerShell starts,
70 MB when the window manager is up, 111 MB once the search launcher is loaded and about 119 MB when idle.

Already there: file search in the launcher uses the Windows Search index (the folders Windows indexes).

Known issues: as in v0.6, except the clipboard note above. The setup window keeps a standard Windows title bar.

Not tested: see docs\TESTING.md.

## v0.6 Alpha, part 2 (2026-12-29)

New
- Workspace names and icons on the bar, and a wallpaper per workspace (your own picture returns on exit).
- Dock pins: pin, unpin and reorder from the dock's right-click menu or the Hub.
- Widget sizes 75, 100, 125 and 150 %, with undo.
- Tiling layouts in the launcher: type "layout" for columns, rows, main and stack, or grid.
- Automatic theme that follows the Windows light or dark setting (off by default), and a light theme, Paper.
  It colors the bar, dock and widgets; the Hub and launcher stay dark.
- Notifications page in the Hub, read from Windows when opened.
- Clipboard history (off by default): text only, in memory, type "clip" in the launcher.

Measured: idle 135 MB private bytes and 0.8 % CPU with none of the new features in use, about 150 MB with them.
Launcher 68-113 ms (396 ms while a layout is running). Power button: taskbar back in 0.3 s, closed in 2.7 s.
Hub: save 0.4 s, apply theme 0.2 s, resize a widget 0.8 s. Dock pin move 0.7 s. Four-window grid 2.4 s.

Fixed
- Two cleanup scripts running together could have replaced your wallpaper with none.
- Undo of a widget resize also puts the widget back where it was.

Known issues
- An enlarged widget can overlap the one below it; move it in the Hub.
- "Pin to dock" on a running window appears only for programs whose icon matches their name (Discord, Brave); pin
  others from the Hub.
- A tiling layout briefly parks windows on another workspace, and may change their order.
- Clipboard history remembers any password a program does not mark as private, until NexusOS stops.

Not tested: notifications and automatic theme from a normal start (the theme was checked by pointing "dark" at
the light theme), per-workspace wallpapers on two screens, pinning a running window from its menu.

## v0.6 Alpha, part 1 (2026-12-29)

Faster
- Nexus Hub runs inside the running NexusOS process: the gear opens it in about 1.3 s the first time and 0.5 s after
  that (it was 2.8 s even with NexusOS off).
- Power button: taskbar back in 0.35 s, everything closed in about 2.4 s (was 4.7 s).
- Themes apply in under 0.6 s, a new widget appears in under 0.9 s (was about 3.4 s).
- Dock updates are sent to Rainmeter directly instead of starting Rainmeter.exe each time.

New
- File search over the whole Windows Search index, in the background.
- Launcher entries for Windows settings, notification center and clipboard history settings.
- HEX and visual color picker with live preview. Wallpaper behind theme cards and in the widget editor.
- Widget editor: snapping, alignment guides, undo and redo of moves.
- Performance graphs with scale and times. Quick settings page: brightness, network, Windows pages.

Fixed
- Widget positions survive a killed or crashed Rainmeter.
- Right-click on a dock icon opens a menu (switch, minimize, close) instead of closing the window.
- Widgets follow the right and bottom edges when the screen size changes.
- Rainmeter is restarted if it stops. Stop no longer races that restart.
- A Hub left open at exit no longer keeps NexusOS half running.

Memory (private bytes)
- Idle: 131-136 MB (v0.5: 125 MB). The guard is 111-118 MB; about 45 MB of it is the ready launcher.
- Hub open: about 208 MB total.
- After the Hub closes, 40-60 MB stays until NexusOS restarts; it did not keep growing over 10 openings.
- Idle CPU: about 1 % when last measured (v0.5: 0.6 %).

## Not done from the v0.6 request
The under-100 MB idle target: PowerShell starts at about 60 MB and the ready launcher adds about 45 MB.

## Known issues
- The first launcher press after a start took 239 ms; later ones 70-106 ms.
- A very first file search after start can take about 2 s.
- The widget editor shows one screen. Moves can be undone; adding and deleting cannot.
- If the guard itself dies, the bar's gear and power buttons do nothing: use Ctrl+Alt+Shift+Q.

## Not tested
Real PC restart, power cut, a real GlazeWM crash, two screens in extended mode (an external monitor was tested
as a single 1920x1080 desktop), unplugging a screen while running, install on another PC, Start menu shortcuts,
the Hub's file pickers, moving the brightness slider, display scaling other than 100 %.
Automatic startup stays off.
