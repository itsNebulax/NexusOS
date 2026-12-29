# Applies the theme editor's system settings. Every value is validated: the widget calls this.
param(
    [ValidateRange(0, 40)][int]$Gap,
    [ValidatePattern('^[0-9a-f]{6}$')][string]$Border,
    [ValidateSet('0', '1')][string]$Borderless,
    [ValidateSet('keep', 'violet', 'ice', 'rose', 'mint', 'custom')][string]$Wallpaper,
    # The Hub reloads GlazeWM itself, once, after rebuilding the generated config.
    [switch]$NoReload
)
$yaml = Join-Path $PSScriptRoot 'glazewm.yaml'
$text = [IO.File]::ReadAllText($yaml)
$on = @('false', 'true')[[int]$Borderless]
$text = $text -replace "inner_gap: '\d+px'", "inner_gap: '${Gap}px'"
$text = $text -replace "(focused_window:[\s\S]*?color: )'#[0-9a-f]{6}'", "`${1}'#$Border'"
$text = $text -replace '(hide_title_bar:\s*\n\s*enabled: )(true|false)', "`${1}$on"
[IO.File]::WriteAllText($yaml, $text)
$cli = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
if (-not $NoReload -and (Get-Process glazewm -ErrorAction SilentlyContinue)) { & $cli command wm-reload-config | Out-Null }
if ($Borderless -eq '0') { & (Join-Path $PSScriptRoot 'recover.ps1') -TitlesOnly | Out-Null }

# guard.ps1 puts the chosen picture back at the next start.
$choice = Join-Path $PSScriptRoot 'wallpaper-choice.txt'
if ($Wallpaper -eq 'keep') { Remove-Item $choice -ErrorAction SilentlyContinue }
if ($Wallpaper -ne 'keep') {
    Set-Content $choice $Wallpaper
    $source = Get-ChildItem (Join-Path $PSScriptRoot "..\wallpapers\$Wallpaper.*") -ErrorAction SilentlyContinue | Where-Object Extension -in '.png', '.jpg', '.jpeg', '.bmp' | Select-Object -First 1
    if (-not $source) { exit 1 }
    Add-Type -Name Paper -Namespace Nexus -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfo(uint a, uint p, string v, uint f);'
    $saved = Join-Path $PSScriptRoot 'original-wallpaper.txt'
    $current = [string](Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper
    # Never remember one of NexusOS's own pictures as the original.
    if (-not (Test-Path $saved) -and $current -notlike '*\NexusOS\wallpapers\*') { [IO.File]::WriteAllText($saved, $current) }
    Copy-Item $source.FullName (Join-Path $PSScriptRoot 'zebar\nexus\data\wallpaper.jpg') -Force
    $null = [Nexus.Paper]::SystemParametersInfo(20, 0, $source.FullName, 3)
}
