# NexusOS

A desktop layer on top of Windows 11: tiling windows and workspaces (GlazeWM), a bar, dock and widgets (Rainmeter),
and a search launcher, settings hub and quick settings panel written in PowerShell. Explorer stays; the taskbar is
hidden while NexusOS runs and restored on exit.

![NexusOS desktop](docs/screenshot.png)

**Alpha.** Restart, window-manager crash, a second PC and two screens are not tested yet: `docs/TESTING.md`.

## Install

1. Download `NexusOS-<version>.zip` from the release page.
2. Right-click the zip, Properties, tick **Unblock**. Windows refuses the unsigned script otherwise.
3. Extract and run `Install NexusOS.cmd`. It installs GlazeWM 3.10.1 (signed, via winget) if missing.
4. Start menu: NexusOS. Uninstall from the Start menu too.

Nothing starts at sign-in and no Windows security setting is changed.

## Use

- Alt+D: apps, files (Windows Search) and Windows settings. Type "layout" to tile, "clip" for clipboard history,
  "quick" for quick settings.
- Alt+1 to Alt+4: workspaces. Alt+Shift+G: gaming mode.
- Bar buttons: quick settings, Hub (themes, widgets, plugins, shortcuts, backup and restore), exit.
- Emergency exit: Ctrl+Alt+Shift+Q.
- Widgets, themes and plugins are data files and cannot run programs: `docs/SDK.md`.

## Numbers (Intel i5-6200U, 8 GB)

104 MB private bytes idle, all NexusOS processes together. Search opens in about 80 to 150 ms.

## Building the package

`powershell -File install.ps1 -Package` needs the portable Rainmeter in `rainmeter\`, which is not in this
repository. It refuses to build if the zip would contain a user folder path, a computer name or an e-mail address.
Rainmeter is GPL v2: publish `rainmeter-5.0.3.5430-source.zip` with every release. Licenses: `third-party/NOTICES.txt`.
