# Writes glazewm.lite.yaml, used by lite and balanced mode, from the main config.
param([switch]$Balanced)
$text = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'glazewm.yaml')) -replace '(?m)^(\s*)(startup|shutdown)_commands: \[.*\]', '$1$2_commands: []'
if ($Balanced) {
    # Balanced keeps its launcher inside its own process, so GlazeWM must not take its key.
    $text = $text -replace "top: '8px'", "top: '44px'" -replace "(?m)^window_rules:\r?\n", "window_rules:`n  - commands: ['ignore']`n    match:`n      - window_process: { equals: 'Rainmeter' }`n"
    $text = $text -replace "(?m)^  - commands: \['shell-exec [^\r\n]*launcher\.ps1[^\r\n]*\r?\n    bindings: \[[^\]\r\n]*\]\r?\n", ''
} else { $text = $text -replace "bottom: '68px'", "bottom: '8px'" }
# Added here so an upgrade that keeps the user's glazewm.yaml still gets them. The Hub floats, and its
# shortcut recorder switches to a mode without the normal bindings so the keys reach it.
$text = $text -replace "(?m)^window_rules:\r?\n", "window_rules:`n  - commands: ['set-floating --centered']`n    match:`n      - window_title: { equals: 'Nexus Hub' }`n      - window_title: { equals: 'NexusOS Setup' }`n  - commands: ['ignore']`n    match:`n      - window_title: { equals: 'NexusOS Menu' }`n"
$text = $text -replace "(?m)^binding_modes:\r?\n", "binding_modes:`n  - name: 'record'`n    keybindings:`n      - commands: ['wm-disable-binding-mode --name record']`n        bindings: ['alt+ctrl+shift+f12']`n"
# Workspace 9 does not exist, so its key would only raise an error.
$text = $text -replace "(?m)^  - commands: \[[^\r\n]*--workspace 9'[^\r\n]*\r?\n    bindings: \[[^\]\r\n]*\]\r?\n", ''
# Apps the user chose to keep floating (dock menu).
$root = Join-Path $PSScriptRoot '..'
. (Join-Path $PSScriptRoot 'settings.ps1')
$float = @((Get-NexusSettings).float)
if ($float) {
    $matches2 = ($float | ForEach-Object { "      - window_process: { equals: '$_' }" }) -join "`n"
    $text = $text -replace "(?m)^window_rules:\r?\n", "window_rules:`n  - commands: ['set-floating --centered']`n    match:`n$matches2`n"
}
# WriteAllText adds no byte order mark; GlazeWM rejects one.
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'glazewm.lite.yaml'), $text)
