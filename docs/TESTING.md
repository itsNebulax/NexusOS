# Checks that need a person

Not run yet. Note the result next to each.

0. **Sleep and wake.** Close the lid with NexusOS running, wait a minute, open it. Expected: bar, dock and widgets in
   place, no taskbar.

1. **Restart.** With NexusOS running, restart Windows from the Start menu. Expected: the taskbar and your wallpaper are
   normal after sign-in, and NexusOS does not start by itself. Start it again: widgets are where you left them.
2. **Power cut.** Same, but hold the power button until the PC is off (save your work first). Expected: the next start
   of NexusOS repairs anything left over.
3. **Window manager crash.** With NexusOS running, end "glazewm.exe" in Task Manager (Details tab). Windows refuses
   scripts permission to do this. Expected: within 10 seconds the taskbar returns and the bar and dock close.
4. **Another PC.** Copy the zip over, follow INSTALL.txt, start it, then uninstall.
5. **Two screens** (Win+P, Extend). Expected: a bar on each screen showing that screen's workspace; Alt+D opens on the
   screen with the active window. Unplug the second screen while running.
6. **Display scaling** at 125% and 150%: Alt+D, the quick settings button and the dock's right-click menu appear
   fully on screen.
7. **Notifications and automatic theme** from a normal start: switch Windows between light and dark.
