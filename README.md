# NexusOS

A Linux-style desktop on top of Windows 11: tiling windows, workspaces, a top bar, a floating dock, widgets and a
search launcher. It uses [GlazeWM](https://github.com/glzr-io/glazewm) for tiling,
[Rainmeter](https://www.rainmeter.net) for the bar, dock and widgets, and PowerShell for everything else. Explorer
stays; the taskbar is hidden while NexusOS runs and restored on exit.

![NexusOS desktop](docs/screenshot.png)

**Alpha.** Restart, sleep and wake, window-manager crash, a second PC and two screens are not tested yet:
[docs/TESTING.md](docs/TESTING.md).

## What it can do

- **Tiling windows** that split the longer side of the focused window, with layouts (columns, rows, main, grid) and
  four workspaces. Apps you choose can always float.
- **Top bar**: workspaces, CPU, memory, battery, clock, quick settings, Hub and exit. One per screen.
- **Dock**: pinned apps and open windows with their real icons; minimize, restore, pin and close from it.
- **Search (Alt+D)**: apps, files (Windows Search), Windows settings, tiling layouts, clipboard history.
- **Quick settings**: notifications, battery, gaming mode, show taskbar.
- **Widgets**: clock, system monitor, volume and more. Drag them where you like.
- **Themes**: eight built in, your own colors, automatic light and dark. The wallpaper follows the theme's colors.
- **Hub**: themes, widgets, plugins, shortcuts, performance, backup and restore.
- **Stays out of the way**: bar and dock hide in fullscreen and maximized apps; saver mode on battery.
- **Recovers**: if NexusOS stops or crashes, your taskbar, wallpaper and title bars come back.
- **Private**: clipboard history is off by default, kept in memory only and expires.

## Install

You need Windows 11.

1. Download `NexusOS-<version>.zip` from the release page.
2. Right-click the zip, Properties, tick **Unblock**. Windows refuses the unsigned script otherwise.
3. Extract and run `Install NexusOS.cmd`. It installs GlazeWM 3.10.1 (signed, via winget) if missing.
4. Start menu: NexusOS. Uninstall from the Start menu too.

Nothing starts at sign-in and no Windows security setting is changed.

## Use

- Alt+D: search. Type "layout" to tile, "clip" for clipboard history, "quick" for quick settings.
- Alt+1 to Alt+4: workspaces. Alt+Shift+G: gaming mode.
- Bar buttons: quick settings, Hub (themes, widgets, plugins, shortcuts, backup and restore), exit.
- Emergency exit: Ctrl+Alt+Shift+Q.
- Widgets, themes and plugins are data files and cannot run programs: `docs/SDK.md`.

## Numbers (Intel i5-6200U, 8 GB)

106 MB private bytes and 0.56 % CPU idle, all NexusOS processes together. Search typically opens in 100 to 150 ms.

## Building the package

`powershell -File install.ps1 -Package` needs the portable Rainmeter in `rainmeter\`, which is not in this
repository. It refuses to build if the zip would contain a user folder path, a computer name or an e-mail address.
Rainmeter is GPL v2: publish `rainmeter-5.0.3.5430-source.zip` with every release. Licenses: `third-party/NOTICES.txt`.

## License

MIT for NexusOS's own code: [LICENSE](LICENSE). `desktop/glazewm.yaml` is GPL v3 (from GlazeWM) and Rainmeter is
GPL v2: `third-party/NOTICES.txt`.
