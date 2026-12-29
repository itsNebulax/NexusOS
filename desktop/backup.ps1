# Saving and restoring your configuration as one data file. Dot-sourced by hub.ps1 and test.ps1, after core.ps1.
# A backup holds settings, themes, widgets, plugins, shortcut keys and widget positions: never scripts or the
# GlazeWM configuration itself, and nothing from the clipboard.

function Get-JsonFiles($folder, $filter = '*.json') {
    Get-ChildItem $folder -Filter $filter -ErrorAction SilentlyContinue | ForEach-Object { @{ name = $_.BaseName; data = (Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json) } }
}
function Get-NexusBackup {
    $positions = [ordered]@{}
    foreach ($skin in Get-WidgetSkins) { $at = Get-SkinPosition $skin; if ($at) { $positions[$skin] = @($at) } }
    [pscustomobject][ordered]@{
        nexusBackup = 1; made = (Get-Date -Format s)
        settings = Get-NexusSettings
        theme = Get-Theme
        themes = @(Get-JsonFiles $themeStore '*.nexustheme')
        widgets = @(Get-JsonFiles $store | ForEach-Object { $_.data })
        plugins = @(Get-JsonFiles $pluginStore | ForEach-Object { $_.data })
        keys = @(Get-NexusShortcuts ([IO.File]::ReadAllText($yamlFile)) | ForEach-Object keys)
        positions = $positions
    }
}
function Save-NexusBackup($path) {
    [IO.File]::WriteAllText("$path.tmp", (ConvertTo-Json (Get-NexusBackup) -Depth 8))
    Move-Item -LiteralPath "$path.tmp" $path -Force
}

# The file is untrusted: everything is checked by the same rules as an import, before anything is written.
# Returns what was left out. Extra themes and widgets you made since the backup are kept.
function Restore-NexusBackup($path, $appIds) {
    $b = Read-Limited $path 524288
    if ($b.nexusBackup -ne 1) { throw 'Not a NexusOS backup.' }
    $skipped = New-Object Collections.Generic.List[string]

    $settings = Test-NexusSettings $b.settings
    # Clipboard history is only ever switched on by hand.
    $settings.clipboard = $settings.clipboard -and (Get-NexusSettings).clipboard
    $settings.setup = $true
    $theme = Test-NexusTheme $b.theme
    $themes = @(foreach ($t in @($b.themes | Where-Object { $_ })) {
        if ([string]$t.name -notmatch '^[A-Za-z0-9 ]{1,40}$') { throw "Bad theme name in the backup." }
        @{ name = [string]$t.name; data = Test-NexusTheme $t.data }
    })
    $widgets = @(foreach ($w in @($b.widgets | Where-Object { $_ })) {
        try { Test-NexusWidget $w $appIds } catch { $skipped.Add("widget $(([string]$w.name) -replace '[^A-Za-z0-9 ]', '') (its app is not on this PC, or it is damaged)") }
    })
    $plugins = @(foreach ($p in @($b.plugins | Where-Object { $_ })) {
        try { $clean = Test-NexusPlugin $p $appIds; $clean.enabled = [bool]$p.enabled; $clean } catch { $skipped.Add("plugin $(([string]$p.name) -replace '[^A-Za-z0-9 ]', '')") }
    })
    $yaml = $null
    try { $yaml = Set-NexusShortcuts ([IO.File]::ReadAllText($yamlFile)) @($b.keys) } catch { $skipped.Add('shortcuts (this version has a different list)') }

    # What is there now, in case the restore was a mistake.
    $safety = Join-Path $root 'backups'
    $null = New-Item -ItemType Directory -Force $safety
    Save-NexusBackup (Join-Path $safety ('before-restore-{0:yyyyMMdd-HHmmss}.nexusbackup' -f (Get-Date)))

    Save-NexusSettings $settings
    foreach ($t in $themes) { Save-Json $t.data (Join-Path $themeStore "$($t.name).nexustheme") }
    foreach ($w in $widgets) { Save-NexusWidget $w }
    foreach ($p in $plugins) { Save-Json $p (Join-Path $pluginStore "$($p.name).json") }
    if ($yaml) { [IO.File]::WriteAllText($yamlFile, $yaml) }
    $null = Set-ThemeFiles $theme
    [pscustomobject]@{ skipped = @($skipped); widgets = @($widgets | ForEach-Object name); positions = $b.positions }
}
# Separate, because a restored widget can only be moved once it is on screen.
function Set-BackupPositions($positions) {
    foreach ($p in @($positions.PSObject.Properties)) {
        if ($p.Name -match '^NexusOS\\[A-Za-z0-9_-]+$' -and @($p.Value).Count -eq 2) { Set-SkinPosition $p.Name $p.Value[0] $p.Value[1] }
    }
}
