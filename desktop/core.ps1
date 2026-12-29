# Checks and file handling behind the Hub: themes, shortcuts, plugins. No UI here, so test.ps1 can run it.
. (Join-Path $PSScriptRoot 'widgets.ps1')
$themeStore = Join-Path $root 'themes'
$pluginStore = Join-Path $root 'plugins'
$fonts = 'Segoe UI', 'Segoe UI Variable Text', 'Bahnschrift', 'Cascadia Mono', 'Consolas'
. (Join-Path $PSScriptRoot 'settings.ps1')
. (Join-Path $PSScriptRoot 'theme.ps1')

function Read-Limited($path, $max = 4096) {
    if ((Get-Item -LiteralPath $path).Length -gt $max) { throw 'That file is too large.' }
    Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Test-Color($value) {
    if ($value -notmatch '^\d{1,3},\d{1,3},\d{1,3}$' -or (([string]$value -split ',') | Where-Object { [int]$_ -gt 255 })) { throw "Bad color: $value" }
    [string]$value
}
function Test-NexusTheme($t) {
    $opacity = [int]$t.opacity; $gap = [int]$t.gap
    if ($opacity -lt 80 -or $opacity -gt 255) { throw 'Opacity must be 80-255.' }
    if ($gap -lt 0 -or $gap -gt 40) { throw 'Gap must be 0-40.' }
    if ($fonts -notcontains [string]$t.font) { throw 'Unknown font.' }
    [pscustomobject][ordered]@{ nexusTheme = 1; accent = Test-Color $t.accent; background = Test-Color $t.background; text = Test-Color $t.text; opacity = $opacity; font = [string]$t.font; gap = $gap }
}

# ---- keyboard shortcuts: only the key lists change, never the commands behind them
$pairPattern = "(?m)^  - commands: \[(?<cmd>[^\r\n]*)\]\r?\n    bindings: \[(?<keys>[^\]\r\n]*)\]"
function Split-Config($yaml) {
    $at = [regex]::Match($yaml, '(?m)^keybindings:').Index
    $yaml.Substring(0, $at), $yaml.Substring($at)
}
function Get-NexusShortcuts($yaml) {
    $i = 0
    foreach ($m in [regex]::Matches((Split-Config $yaml)[1], $pairPattern)) {
        $cmd = $m.Groups['cmd'].Value
        $label = if ($cmd -match 'launcher\.ps1') { 'Search launcher' } elseif ($cmd -match 'git-bash|shell-exec powershell\.exe') { 'Terminal' } else { $cmd -replace "'", '' -replace 'shell-exec ', 'open ' }
        [pscustomobject]@{ index = $i++; label = $label; command = $cmd; keys = ($m.Groups['keys'].Value -replace "'", '') }
    }
}
# Returns one clean key list per entry, or throws.
function Test-NexusKeys($lists) {
    $seen = @{}
    foreach ($list in $lists) {
        $keys = @(([string]$list).ToLower() -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if (-not $keys) { throw 'Every action needs at least one shortcut.' }
        foreach ($k in $keys) {
            if ($k -notmatch '^((alt|ctrl|shift|win)\+){1,4}([a-z0-9]|f([1-9]|1[0-2])|enter|space|tab|left|right|up|down)$' -or $k -notmatch '(alt|ctrl|win)\+') { throw "Not a usable shortcut: $k (example: alt+shift+x)" }
            $parts = $k -split '\+'
            $same = (@($parts[0..($parts.Count - 2)] | Sort-Object) + $parts[-1]) -join '+'
            if (@('alt+ctrl+shift+q', 'alt+tab', 'alt+f4', 'win+l') -contains $same) { throw "$k is reserved." }
            if ($seen.ContainsKey($same)) { throw "$k is used twice." }
            $seen[$same] = $true
        }
        , $keys
    }
}
function Set-NexusShortcuts($yaml, $lists) {
    $clean = @(Test-NexusKeys $lists)
    $head, $tail = Split-Config $yaml
    if ($clean.Count -ne [regex]::Matches($tail, $pairPattern).Count) { throw 'The shortcut list changed; reopen the Hub.' }
    $script:n = 0
    $tail = [regex]::Replace($tail, $pairPattern, [Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $keys = ($clean[$script:n++] | ForEach-Object { "'$_'" }) -join ', '
        $m.Value.Substring(0, $m.Value.IndexOf('bindings:')) + "bindings: [$keys]"
    })
    $head + $tail
}
# Shortcut text to the numbers RegisterHotKey takes.
function Get-NexusHotkey($key) {
    $parts = $key -split '\+'
    $mods = 0
    foreach ($p in $parts) { $mods = $mods -bor [int](@{ alt = 1; ctrl = 2; shift = 4; win = 8 }[$p]) }
    $last = $parts[-1]
    $named = @{ enter = 13; space = 32; tab = 9; left = 37; up = 38; right = 39; down = 40 }
    $vk = if ($named.ContainsKey($last)) { $named[$last] } elseif ($last -match '^f(\d+)$') { 111 + [int]$matches[1] } else { [int][char]$last.ToUpper() }
    $mods, $vk
}

# Where a widget sits on the desktop. A running Rainmeter is told to move and to remember it; otherwise its ini is edited.
function Set-SkinPosition($skin, [int]$x, [int]$y) {
    $ini = Join-Path $root 'rainmeter\Rainmeter.ini'
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
        $rm = Join-Path $root 'rainmeter\Rainmeter.exe'
        # Rainmeter saves a !Move when it quits, so a killed Rainmeter forgets it.
        # Rainmeter's own edge snapping would pull the widget off the spot the editor chose.
        Start-Process $rm -ArgumentList "[!SnapEdges 0 $skin][!Move $x $y $skin]"
        # Noted now, not at the next periodic save, so a crash straight after cannot lose it.
        $map = [ordered]@{}
        try { if (Test-Path $positionFile) { ([IO.File]::ReadAllText($positionFile) | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $map[$_.Name] = @($_.Value) } } } catch { }
        $map[$skin] = @($x, $y)
        [IO.File]::WriteAllText($positionFile, (ConvertTo-Json $map -Compress))
        $script:savedPositions = $null
        return
    }
    $text = if (Test-Path $ini) { [IO.File]::ReadAllText($ini) } else { "[Rainmeter]`r`n" }
    $pattern = "(?m)^\[$([regex]::Escape($skin))\][^\[]*"
    $section = [regex]::Match($text, $pattern).Value
    if (-not $section) { $text = $text.TrimEnd() + "`r`n`r`n[$skin]`r`nActive=1`r`nWindowX=$x`r`nWindowY=$y`r`nDraggable=1`r`nSnapEdges=0`r`n" }
    else {
        $new = $section
        foreach ($pair in @(@('WindowX', $x), @('WindowY', $y), @('SnapEdges', 0))) {
            $line = "$($pair[0])=$($pair[1])"
            $new = if ($new -match "(?m)^$($pair[0])=") { $new -replace "(?m)^$($pair[0])=[^\r\n]*", $line } else { $new.TrimEnd() + "`r`n$line`r`n`r`n" }
        }
        $text = $text.Replace($section, $new)
    }
    [IO.File]::WriteAllText($ini, $text, [Text.Encoding]::Unicode)
}

# Rainmeter only writes moved positions when it quits, so a running one is asked through its windows.
function Get-SkinPosition($skin, $running = [bool](Get-Process Rainmeter -ErrorAction SilentlyContinue)) {
    $ini = Join-Path $root 'rainmeter\Rainmeter.ini'
    if ($running) {
        if (-not ('Nexus.Skin' -as [type])) {
            Add-Type -Name Skin -Namespace Nexus -MemberDefinition '[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; } [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern System.IntPtr FindWindow(string cls, string title); [DllImport("user32.dll")] public static extern bool GetWindowRect(System.IntPtr h, out Rect r);'
        }
        $name = if ($skin -match '\\(Clock|System|Volume)$') { "$($matches[1]).ini" } else { 'widget.ini' }
        # The window is titled with the plain full path, without the "desktop\.." that $root carries.
        $h = [Nexus.Skin]::FindWindow('RainmeterMeterWindow', [IO.Path]::GetFullPath((Join-Path $root "rainmeter\Skins\$skin\$name")))
        if ($h -ne [IntPtr]::Zero) { $r = New-Object Nexus.Skin+Rect; $null = [Nexus.Skin]::GetWindowRect($h, [ref]$r); return $r.Left, $r.Top }
    }
    $text = if (Test-Path $ini) { [IO.File]::ReadAllText($ini) } else { '' }
    $section = [regex]::Match($text, "(?m)^\[$([regex]::Escape($skin))\][^\[]*").Value
    $x = [regex]::Match($section, '(?m)^WindowX=(-?\d+)'); $y = [regex]::Match($section, '(?m)^WindowY=(-?\d+)')
    if ($x.Success -and $y.Success) { [int]$x.Groups[1].Value, [int]$y.Groups[1].Value }
}
# A killed or crashed Rainmeter forgets moves, so NexusOS keeps its own note of where widgets are.
$positionFile = Join-Path $root 'rainmeter\positions.json'
function Get-WidgetSkins {
    'NexusOS\Clock', 'NexusOS\System', 'NexusOS\Volume'
    Get-ChildItem $store -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object { "NexusOS\$(Get-NexusSkinName $_.BaseName)" }
}
function Save-Positions {
    $map = [ordered]@{}
    $running = [bool](Get-Process Rainmeter -ErrorAction SilentlyContinue)
    foreach ($skin in Get-WidgetSkins) { $at = Get-SkinPosition $skin $running; if ($at) { $map[$skin] = @($at) } }
    if (-not $map.Count) { return }
    $json = ConvertTo-Json $map -Compress
    if ($json -ceq $script:savedPositions) { return }
    # Written aside and swapped in, so a power cut cannot leave half a file.
    [IO.File]::WriteAllText("$positionFile.tmp", $json)
    Move-Item -LiteralPath "$positionFile.tmp" $positionFile -Force
    $script:savedPositions = $json
}
# The note is only for crashes. After a clean quit Rainmeter's own ini is the newer of the two.
function Clear-Positions {
    foreach ($try in 1..30) { if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) { break }; Start-Sleep -Milliseconds 100 }
    if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) { Remove-Item $positionFile -ErrorAction SilentlyContinue }
}
# Only for a Rainmeter that is not running: it reads these from its ini when it starts.
function Restore-Positions {
    if ((Get-Process Rainmeter -ErrorAction SilentlyContinue) -or -not (Test-Path $positionFile)) { return }
    try { $map = [IO.File]::ReadAllText($positionFile) | ConvertFrom-Json } catch { return }
    foreach ($p in $map.PSObject.Properties) {
        if ($p.Name -match '^NexusOS\\[A-Za-z0-9_-]+$' -and @($p.Value).Count -eq 2) { Set-SkinPosition $p.Name $p.Value[0] $p.Value[1] }
    }
}

# Widgets are placed in pixels. When the screen size changes, those near the right or bottom edge keep their
# distance from it instead of ending up mid-screen.
function Move-ToScreen([int]$width, [int]$height) {
    $note = Join-Path $root 'rainmeter\screen.txt'
    $old = [regex]::Match([string](Get-Content $note -ErrorAction SilentlyContinue), '^(\d+)x(\d+)$')
    if ($old.Success -and ([int]$old.Groups[1].Value -ne $width -or [int]$old.Groups[2].Value -ne $height)) {
        $oldWidth = [int]$old.Groups[1].Value; $oldHeight = [int]$old.Groups[2].Value
        foreach ($skin in Get-WidgetSkins) {
            $at = Get-SkinPosition $skin
            if (-not $at) { continue }
            $x = if ($at[0] + 88 -gt $oldWidth / 2) { $width - ($oldWidth - $at[0]) } else { $at[0] }
            $y = if ($at[1] + 36 -gt $oldHeight / 2) { $height - ($oldHeight - $at[1]) } else { $at[1] }
            Set-SkinPosition $skin ([Math]::Max(0, $x)) ([Math]::Max(0, $y))
        }
    }
    Set-Content $note "${width}x$height"
}

# Loads a widget's skin. A new one would land at 0,0 on top of the bar, so it gets its own spot once.
function Show-Widget($name) {
    $rm = Join-Path $root 'rainmeter\Rainmeter.exe'
    $skin = "NexusOS\$(Get-NexusSkinName $name)"
    $ini = Join-Path $root 'rainmeter\Rainmeter.ini'
    $new = -not (Select-String -Path $ini -SimpleMatch "[$skin]" -Quiet)
    Start-Process $rm -ArgumentList "[!ActivateConfig $skin widget.ini]"
    if (-not $new) { return }
    $n = [array]::IndexOf(@(Get-ChildItem $store -Filter *.json | ForEach-Object BaseName), [string]$name)
    Start-Sleep -Milliseconds 200
    Start-Process $rm -ArgumentList "[!Move $(16 + ($n % 5) * 188) $(48 + [Math]::Floor($n / 5) * 84) $skin]"
}

# ---- plugins: one JSON file holding data-only widgets and at most one theme
function Test-NexusPlugin($p, $appIds) {
    $name = ([string]$p.name).Trim()
    if ($p.nexusPlugin -ne 1) { throw 'Not a NexusOS plugin file.' }
    if ($name -notmatch '^[A-Za-z0-9 ]{1,24}$' -or $name -match '^(con|prn|aux|nul|com\d|lpt\d)$') { throw 'Plugin name: 1-24 letters, digits or spaces.' }
    if ([string]$p.version -notmatch '^\d{1,3}(\.\d{1,3}){0,2}$') { throw 'Version must look like 1.0.' }
    $widgets = @($p.widgets | Where-Object { $_ })
    if ($widgets.Count -gt 8) { throw 'A plugin holds 8 widgets at most.' }
    $widgets = @($widgets | ForEach-Object { Test-NexusWidget $_ $appIds })
    if (@($widgets.name | Sort-Object -Unique).Count -ne $widgets.Count) { throw 'Two widgets in the plugin share a name.' }
    $theme = if ($p.theme) { Test-NexusTheme $p.theme }
    if (-not $widgets -and -not $theme) { throw 'The plugin is empty.' }
    $about = ([string]$p.description) -replace '[\r\n]+', ' '
    [pscustomobject][ordered]@{ nexusPlugin = 1; name = $name; version = [string]$p.version; description = $about.Substring(0, [Math]::Min(200, $about.Length)); enabled = $true; widgets = $widgets; theme = $theme }
}
function Save-Json($value, $path) {
    $null = New-Item -ItemType Directory -Force (Split-Path $path)
    ConvertTo-Json $value -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
}
function Install-NexusPlugin($p) {
    # Every collision is checked before the first write.
    if (Test-Path (Join-Path $pluginStore "$($p.name).json")) { throw "$($p.name) is already installed." }
    foreach ($w in $p.widgets) { Test-WidgetFree $w.name }
    if ($p.theme -and (Test-Path (Join-Path $themeStore "$($p.name).nexustheme"))) { throw "You already have a theme called $($p.name)." }
    foreach ($w in $p.widgets) { Save-NexusWidget $w }
    if ($p.theme) { Save-Json $p.theme (Join-Path $themeStore "$($p.name).nexustheme") }
    Save-Json $p (Join-Path $pluginStore "$($p.name).json")
}
function Get-NexusPlugins {
    Get-ChildItem $pluginStore -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json }
}
# A stored widget belongs to a plugin only while it is still exactly what the plugin wrote.
function Test-Owned($w) {
    $path = Join-Path $store "$($w.name).json"
    (Test-Path -LiteralPath $path) -and ((Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json | ConvertTo-Json -Compress) -ceq (ConvertTo-Json $w -Compress))
}
function Test-WidgetFree($name) { if (Test-Path (Join-Path $store "$name.json")) { throw "You already have a widget called $name." } }
function Set-NexusPluginState($p, [bool]$enabled) {
    if ($enabled) { foreach ($w in @($p.widgets)) { if (-not (Test-Owned $w)) { Test-WidgetFree $w.name } } }
    foreach ($w in @($p.widgets)) { if ($enabled) { Save-NexusWidget $w } elseif (Test-Owned $w) { Remove-NexusWidget $w.name } }
    $p.enabled = $enabled
    Save-Json $p (Join-Path $pluginStore "$($p.name).json")
}
function Remove-NexusPlugin($p) {
    if ($p.name -notmatch '^[A-Za-z0-9 ]{1,24}$') { return }
    foreach ($w in @($p.widgets)) { if (Test-Owned $w) { Remove-NexusWidget $w.name } }
    if ($p.theme) { Remove-Item (Join-Path $themeStore "$($p.name).nexustheme") -ErrorAction SilentlyContinue }
    Remove-Item (Join-Path $pluginStore "$($p.name).json") -ErrorAction SilentlyContinue
}
