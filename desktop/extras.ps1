# Desktop features the guard runs: wallpaper per workspace, automatic light/dark, clipboard history, tiling
# layouts. All of it reacts to events; nothing here polls. Dot-sourced by balanced.ps1.
Add-Type -Name Desk -Namespace Nexus -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfo(uint a, uint p, string v, uint f); [DllImport("user32.dll", CharSet = CharSet.Unicode, EntryPoint = "SystemParametersInfo")] public static extern bool GetWallpaper(uint a, uint n, System.Text.StringBuilder v, uint f); [DllImport("user32.dll")] public static extern bool AddClipboardFormatListener(System.IntPtr h);'
$script:settings = Get-NexusSettings

# ---- wallpaper: the workspace's own picture if one is chosen, else the NexusOS one in the theme's colors. Set without saving it, so a restart brings back the user's own picture.
$original = Join-Path $PSScriptRoot 'original-wallpaper.txt'
$script:wallpaper = $null
$script:themePicture = ''
$script:themeStamp = $null
# Looked at again only when the colors have been written since.
function Get-ThemeWallpaper {
    $stamp = [IO.File]::GetLastWriteTimeUtc($themeFile)
    if ($stamp -ne $script:themeStamp) {
        $script:themeStamp = $stamp
        try {
            $t = Get-Theme
            $script:themePicture = New-ThemeWallpaper $t.accent $t.background (Join-Path $root 'wallpapers\violet.png') (Join-Path $root 'wallpapers\themed')
        } catch { Write-Trace "wallpaper: $($_.Exception.Message)" }
    }
    $script:themePicture
}
function Set-WorkspaceWallpaper($name) {
    $wanted = [string]$script:settings.workspaces.$name.wallpaper
    if ($wanted -and -not (Test-Path -LiteralPath $wanted)) { $wanted = '' }
    if (-not $wanted) { $wanted = [string](Get-ThemeWallpaper) }
    if (-not $wanted) { return }
    if (-not (Test-Path $original)) {
        # recover.ps1 puts this back on exit, power button, and after a crash.
        $now = New-Object Text.StringBuilder 520
        $null = [Nexus.Desk]::GetWallpaper(0x73, 520, $now, 0)
        [IO.File]::WriteAllText($original, $now.ToString())
    }
    if ($wanted -ceq $script:wallpaper) { return }
    $script:wallpaper = $wanted
    $null = [Nexus.Desk]::SystemParametersInfo(20, 0, $wanted, 0)
}

# ---- automatic light and dark, following the Windows setting. Only reads it.
function Update-AutoTheme {
    if (-not $script:settings.auto.on) { return }
    $light = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction SilentlyContinue).AppsUseLightTheme
    $name = if ($light) { $script:settings.auto.light } else { $script:settings.auto.dark }
    $path = Join-Path $themeStore "$name.nexustheme"
    if (-not (Test-Path -LiteralPath $path)) { return }
    $theme = Test-NexusTheme (Read-Limited $path)
    if ((Get-Theme).accent -eq $theme.accent -and (Get-Theme).background -eq $theme.background) { return }
    $null = Set-ThemeFiles $theme
    Update-Skin
    Write-Trace "theme $name"
}

# ---- clipboard history: text only, kept in memory, never written to disk or to the log. Off until switched on;
# each copy is forgotten after the chosen number of minutes.
$clips = New-Object Collections.Generic.List[object]
$script:ownClip = $null
function Read-Clipboard {
    if (-not $script:settings.clipboard) { return }
    try {
        $data = [Windows.Clipboard]::GetDataObject()
        if (-not $data -or -not $data.GetDataPresent([Windows.DataFormats]::UnicodeText)) { return }
        # Password managers mark what must not be remembered.
        foreach ($mark in 'ExcludeClipboardContentFromMonitorProcessing', 'Clipboard Viewer Ignore') { if ($data.GetDataPresent($mark)) { return } }
        if ($data.GetDataPresent('CanIncludeInClipboardHistory')) {
            $stream = $data.GetData('CanIncludeInClipboardHistory')
            if ($stream -isnot [IO.Stream] -or $stream.ReadByte() -eq 0) { return }
        }
        $text = [string]$data.GetData([Windows.DataFormats]::UnicodeText)
        if (-not $text.Trim() -or $text.Length -gt 4000 -or $text -ceq $script:ownClip) { return }
        Add-Clip $text
    } catch { }
}
function Add-Clip([string]$text) {
    for ($i = $clips.Count - 1; $i -ge 0; $i--) { if ($clips[$i].text -ceq $text) { $clips.RemoveAt($i) } }
    $clips.Insert(0, @{ text = $text; at = [DateTime]::UtcNow })
    while ($clips.Count -gt 25) { $clips.RemoveAt($clips.Count - 1) }
}
function Remove-OldClips {
    $cut = [DateTime]::UtcNow.AddMinutes(-$script:settings.clipMinutes)
    $gone = $false
    for ($i = $clips.Count - 1; $i -ge 0; $i--) { if ($clips[$i].at -lt $cut) { $clips.RemoveAt($i); $gone = $true } }
    # The launcher may still hold rows from the last time it was open.
    if ($gone) { $script:ownClip = $null; if ($list) { $list.Items.Clear() } }
}
# Forgets NexusOS's own list; what Windows has on the clipboard right now is left alone.
function Clear-Clips { $clips.Clear(); $script:ownClip = $null; if ($list) { $list.Items.Clear() } }
function Copy-Clip($text) { $script:ownClip = $text; try { [Windows.Clipboard]::SetText($text) } catch { } }

# ---- tiling layouts, built from the two things GlazeWM offers: which way to split, and re-tiling a window.
# The windows under a workspace, which may sit inside split containers.
function Get-Leaves($node) {
    if ($node.type -eq 'window') { return $node }
    foreach ($child in @($node.children)) { if ($child) { Get-Leaves $child } }
}
function Get-Tiles {
    $space = (& $cli query workspaces | ConvertFrom-Json).data.workspaces | Where-Object hasFocus | Select-Object -First 1
    @(Get-Leaves $space | Where-Object { $_.state.type -eq 'tiling' } | Sort-Object x, y)
}
function Set-Tiling($layout) {
    $windows = @(Get-Tiles)
    if ($windows.Count -lt 2) { return }
    $ids = @($windows | ForEach-Object id)
    Write-Trace "layout $layout for $($ids.Count) windows"
    # Re-tiling a floating window returns it to its old spot, so the windows are parked on another
    # workspace and brought back one by one: each lands beside whatever has the focus.
    $here = (& $cli query workspaces | ConvertFrom-Json).data.workspaces | Where-Object hasFocus | Select-Object -First 1 -ExpandProperty name
    # Not one that another monitor is showing, or the parked windows would flash up there.
    $shown = @((& $cli query workspaces | ConvertFrom-Json).data.workspaces | Where-Object isDisplayed | ForEach-Object name)
    $park = @('4', '3', '2', '1') | Where-Object { $_ -ne $here -and $shown -notcontains $_ } | Select-Object -First 1
    if (-not $park) { return }
    foreach ($id in $ids[1..($ids.Count - 1)]) { $null = & $cli command --id $id move --workspace $park }
    for ($i = 1; $i -lt $ids.Count; $i++) {
        # Which window the next one is tiled beside, and in which direction.
        $beside, $direction = switch ($layout) {
            'columns' { ($i - 1), 'horizontal' }
            'rows' { ($i - 1), 'vertical' }
            'main' { if ($i -eq 1) { 0, 'horizontal' } else { ($i - 1), 'vertical' } }
            'grid' { if ($i -eq 1) { 0, 'horizontal' } else { ($i - 2), 'vertical' } }
        }
        $null = & $cli command focus --container-id $ids[$beside]
        $null = & $cli command --id $ids[$beside] set-tiling-direction $direction
        $null = & $cli command --id $ids[$i] move --workspace $here
    }
    $null = & $cli command focus --container-id $ids[0]
}

# Settings saved in the Hub: read them again and redraw what they change. Redrawing the skins takes a moment,
# so it is skipped when only the wallpaper, theme choice or clipboard switch changed.
function Get-Drawn($s) { ConvertTo-Json @($s.pins, $s.scale, @('1', '2', '3', '4' | ForEach-Object { $s.workspaces.$_.name; $s.workspaces.$_.icon })) -Depth 4 -Compress }
$script:drawn = Get-Drawn $script:settings
function Update-Settings {
    $script:settings = Get-NexusSettings
    $now = Get-Drawn $script:settings
    if (-not $script:settings.clipboard) { Clear-Clips } else { Remove-OldClips }
    $script:wallpaper = $null
    if ($now -cne $script:drawn) {
        $script:drawn = $now
        & (Join-Path $PSScriptRoot 'skins.ps1')
        Update-Skin
    }
    Set-WorkspaceWallpaper (Invoke-Wm 'query workspaces').workspaces.Where({ $_.hasFocus })[0].name
    Update-AutoTheme
}
