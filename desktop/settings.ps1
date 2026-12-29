# Choices the Hub makes and the running desktop reads: workspaces, dock pins, widget sizes, automatic theme,
# clipboard history. One file, checked on the way in; a damaged one gives the defaults. Dot-sourced by core.ps1.
$settingsFile = Join-Path $root 'settings.json'
$workspaceIcons = [ordered]@{ home = 0xE80F; web = 0xE774; code = 0xE943; chat = 0xE8BD; music = 0xE8D6; games = 0xE7FC; art = 0xE771; work = 0xE821; star = 0xE734; mail = 0xE715 }
$builtinPins = 'builtin:apps', 'builtin:files', 'builtin:terminal', 'builtin:tasks'
$widgetSizes = 0.75, 1.0, 1.25, 1.5
$clipTimes = 10, 30, 60, 240

function Test-NexusSettings($raw) {
    $spaces = [ordered]@{}
    foreach ($n in '1', '2', '3', '4') {
        $w = $raw.workspaces.$n
        # Only letters, digits and spaces reach the bar, so a name cannot become a Rainmeter command.
        $name = (([string]$w.name) -replace '[^\p{L}\p{Nd} ]', '').Trim()
        if ($name.Length -gt 10) { $name = $name.Substring(0, 10) }
        $spaces[$n] = [ordered]@{ name = $name; icon = $(if ($workspaceIcons.Contains([string]$w.icon)) { [string]$w.icon } else { '' })
            wallpaper = $(if ([string]$w.wallpaper -match '^[A-Za-z]:\\[^"<>|*?]+\.(png|jpe?g|bmp)$') { [string]$w.wallpaper } else { '' }) }
    }
    $pins = @(if ($null -eq $raw.pins) { $builtinPins } else {
        @($raw.pins) | Where-Object { $builtinPins -contains [string]$_.id -or ([string]$_) -in $builtinPins -or ([string]$_.id -and [string]$_.id -notmatch '["\[\]#%\r\n]') } |
            ForEach-Object { if ($_ -is [string]) { $_ } else { [ordered]@{ id = [string]$_.id; name = ((([string]$_.name) -replace '["\[\]#%\r\n]', ' ').Trim()) } } } | Select-Object -First 8 })
    $scale = [ordered]@{}
    if ($raw.scale) { foreach ($p in $raw.scale.PSObject.Properties) { if ($p.Name -match '^NexusOS\\[A-Za-z0-9_-]+$' -and $widgetSizes -contains [double]$p.Value) { $scale[$p.Name] = [double]$p.Value } } }
    [pscustomobject]@{
        workspaces = [pscustomobject]$spaces; pins = $pins; scale = [pscustomobject]$scale; clipboard = [bool]$raw.clipboard
        clipMinutes = $(if ($clipTimes -contains [int]$raw.clipMinutes) { [int]$raw.clipMinutes } else { 30 }); setup = [bool]$raw.setup
        saver = $(if ([string]$raw.saver -in 'auto', 'on', 'off') { [string]$raw.saver } else { 'auto' })
        autoTile = $(if ($null -eq $raw.autoTile) { $true } else { [bool]$raw.autoTile })
        # Process names whose windows are never tiled. They go into the window manager's rules, so only plain names.
        float = @($raw.float | ForEach-Object { [string]$_ } | Where-Object { $_ -match '^[A-Za-z0-9 ._-]{1,60}$' } | Select-Object -Unique -First 30)
        auto = [pscustomobject]@{ on = [bool]$raw.auto.on; light = $(if ([string]$raw.auto.light -match '^[A-Za-z0-9 ]{1,40}$') { [string]$raw.auto.light } else { 'Paper' }); dark = $(if ([string]$raw.auto.dark -match '^[A-Za-z0-9 ]{1,40}$') { [string]$raw.auto.dark } else { 'Violet' }) }
    }
}
function Get-NexusSettings {
    $raw = $null
    if (Test-Path $settingsFile) { try { $raw = [IO.File]::ReadAllText($settingsFile) | ConvertFrom-Json } catch { } }
    Test-NexusSettings $raw
}
function Save-NexusSettings($settings) {
    $mutex = New-Object Threading.Mutex($false, 'NexusOS.Settings')
    $null = $mutex.WaitOne(2000)
    try {
        [IO.File]::WriteAllText("$settingsFile.tmp", (ConvertTo-Json (Test-NexusSettings $settings) -Depth 5))
        Move-Item -LiteralPath "$settingsFile.tmp" $settingsFile -Force
    } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

# A skin drawn larger or smaller: every plain number that places or sizes something. Scale 1 changes nothing.
function Set-SkinScale([string]$text, [double]$scale) {
    if ($scale -eq 1.0) { return $text }
    $text = [regex]::Replace($text, '(?m)^(X|Y|W|H|FontSize)=(\d+(?:\.\d+)?)(\r?)$', [Text.RegularExpressions.MatchEvaluator] { param($m) '{0}={1}{2}' -f $m.Groups[1].Value, [Math]::Round([double]$m.Groups[2].Value * $scale), $m.Groups[3].Value })
    [regex]::Replace($text, '(?m)^Shape=Rectangle ([^|\r\n]+)', [Text.RegularExpressions.MatchEvaluator] { param($m)
        # Sizes are numbers or a simple "(176-1)".
        'Shape=Rectangle ' + (($m.Groups[1].Value.Trim() -split ',' | ForEach-Object {
            $number = if ($_ -match '^\((\d+)-(\d+)\)$') { [double]$matches[1] - [double]$matches[2] } else { [double]$_ }
            [Math]::Round($number * $scale, 1) }) -join ',') + ' ' })
}
function Get-SkinScale($skin) { $s = (Get-NexusSettings).scale.$skin; if ($s) { [double]$s } else { 1.0 } }
function Set-FileScale($path, $skin) {
    $scale = Get-SkinScale $skin
    if ($scale -ne 1.0 -and (Test-Path $path)) { [IO.File]::WriteAllText($path, (Set-SkinScale ([IO.File]::ReadAllText($path)) $scale), [Text.Encoding]::Unicode) }
}
