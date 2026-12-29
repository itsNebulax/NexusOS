# Reading and applying a theme, shared by the Hub and the running desktop. Dot-sourced by core.ps1.
$themeFile = Join-Path $skins '@Resources\theme.inc'
$yamlFile = Join-Path $PSScriptRoot 'glazewm.yaml'
$glaze = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
function Get-Theme {
    $vars = @{}
    Get-Content $themeFile -ErrorAction SilentlyContinue | ForEach-Object { if ($_ -match '^(\w+)=(.*)$') { $vars[$matches[1]] = $matches[2] } }
    if (-not $vars.Accent) { return Read-Limited (Join-Path $themeStore 'Violet.nexustheme') }
    $yaml = Get-Content $yamlFile -Raw
    [pscustomobject]@{
        nexusTheme = 1
        accent = ($vars.Accent -replace ',\d+$', ''); background = ($vars.Bg -replace ',\d+$', ''); text = ($vars.Text -replace ',\d+$', '')
        opacity = [int]($vars.Bg -split ',')[3]; font = $vars.Font
        gap = [int][regex]::Match($yaml, "inner_gap: '(\d+)px'").Groups[1].Value
    }
}
# Reloads GlazeWM. A running lite or balanced session reads a generated copy, rebuilt in the same mode.
function Update-Wm {
    if (-not (Get-Process glazewm -ErrorAction SilentlyContinue)) { return }
    $lite = Join-Path $PSScriptRoot 'glazewm.lite.yaml'
    if (Test-Path $lite) { & (Join-Path $PSScriptRoot 'make-config.ps1') -Balanced:([bool](Select-String -Path $lite -Pattern "equals: 'Rainmeter'" -Quiet)) }
    $out = & $glaze command wm-reload-config | Out-String
    if ($out -match '"success":\s*false') { throw 'GlazeWM rejected the configuration.' }
}
# Writes the colors the skins read and tells GlazeWM; returns the checked theme.
function Set-ThemeFiles($t) {
    $t = Test-NexusTheme $t
    $null = New-Item -ItemType Directory -Force (Split-Path $themeFile)
    $rgb = [int[]]($t.background -split ',')
    # Grey labels have to stay readable on a light panel as well as a dark one.
    $dim = if (($rgb[0] * 3 + $rgb[1] * 6 + $rgb[2]) / 10 -gt 128) { '92,88,108' } else { '147,143,168' }
    @('[Variables]', "Bg=$($t.background),$($t.opacity)", "Line=$($t.accent),70", "Accent=$($t.accent),255", "AccentRgb=$($t.accent)", "Text=$($t.text),255", "Dim=$dim,255", "Font=$($t.font)", 'Icons=Segoe Fluent Icons') |
        Set-Content $themeFile -Encoding Unicode
    $hex = -join (($t.accent -split ',') | ForEach-Object { '{0:x2}' -f [int]$_ })
    $hidden = [int][bool]((Get-Content $yamlFile -Raw) -match 'hide_title_bar:\s*\n\s*enabled: true')
    & (Join-Path $PSScriptRoot 'apply.ps1') -Gap $t.gap -Border $hex -Borderless "$hidden" -Wallpaper 'keep' -NoReload | Out-Null
    Update-Wm
    $t
}
