# Runs NexusOS and repairs the desktop however it ends (exit or crash).
param([switch]$Lite, [switch]$Balanced)
# The same desktop takes about a third less memory in Windows' own 32-bit PowerShell, so it runs there.
$small = "$env:windir\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"
if ([Environment]::Is64BitProcess -and (Test-Path $small)) {
    $mode = @(if ($Lite) { '-Lite' }; if ($Balanced) { '-Balanced' })
    Start-Process $small -WindowStyle Hidden -ArgumentList (@('-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'RemoteSigned', '-File', ('"' + $PSCommandPath + '"')) + $mode)
    return
}
$startClock = [Diagnostics.Stopwatch]::StartNew()
$cli = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
$rm = Join-Path $PSScriptRoot '..\rainmeter\Rainmeter.exe'
$gw = 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe'
$config = Join-Path $PSScriptRoot 'glazewm.yaml'
$session = Join-Path $PSScriptRoot 'session.txt'
function Get-GlazeIds { Get-CimInstance Win32_Process -Filter "Name='glazewm.exe'" | ForEach-Object { "$($_.ProcessId):$($_.CreationDate.Ticks)" } }
$first = $false
$mutex = New-Object Threading.Mutex($true, 'NexusOS.Guard', [ref]$first)
if (-not $first) { return }
# Rainmeter runs once per user: beside one of your own, NexusOS would get no bar and would close yours on exit.
if (Get-CimInstance Win32_Process -Filter "Name='Rainmeter.exe'" | Where-Object ExecutablePath -ne ([IO.Path]::GetFullPath($rm))) {
    $null = (New-Object -ComObject WScript.Shell).Popup('Close your own Rainmeter first, then start NexusOS.', 0, 'NexusOS', 48)
    return
}
if (Get-Process glazewm -ErrorAction SilentlyContinue) {
    # NexusOS's GlazeWM without a guard is shut down and started over; one you started yourself is left alone.
    # Its command line cannot be read, so it is recognised by the process ids noted when it was started.
    $note = "$(Get-Content $session -ErrorAction SilentlyContinue)"
    if (-not (Get-GlazeIds | Where-Object { $note.Split(' ') -contains $_ })) { return }
    & $cli command wm-exit | Out-Null
    Start-Sleep 3
    if (Get-Process Rainmeter -ErrorAction SilentlyContinue) { & $rm '!Quit' }
}
# Whatever a killed or powered-off session left behind is repaired first.
& (Join-Path $PSScriptRoot 'recover.ps1') | Out-Null
if ($Lite -or $Balanced) {
    & (Join-Path $PSScriptRoot 'make-config.ps1') -Balanced:$Balanced
    $config = Join-Path $PSScriptRoot 'glazewm.lite.yaml'
}
$choice = Join-Path $PSScriptRoot 'wallpaper-choice.txt'
if (-not ($Lite -or $Balanced) -and (Test-Path $choice)) {
    $yaml = Get-Content (Join-Path $PSScriptRoot 'glazewm.yaml') -Raw
    $gap = [int]([regex]::Match($yaml, "inner_gap: '(\d+)px'").Groups[1].Value)
    $border = [regex]::Match($yaml, "focused_window:[\s\S]*?color: '#([0-9a-f]{6})'").Groups[1].Value
    $hidden = [int][bool]($yaml -match 'hide_title_bar:\s*\n\s*enabled: true')
    & (Join-Path $PSScriptRoot 'apply.ps1') -Gap $gap -Border $border -Borderless "$hidden" -Wallpaper ((Get-Content $choice -Raw).Trim())
}
# Lite mode has no dock, so it keeps the taskbar.
if (-not $Lite) { & (Join-Path $PSScriptRoot 'taskbar.ps1') }
Start-Process $gw -ArgumentList 'start', ('--config="' + $config + '"')
# Carry on as soon as the window manager answers on its local socket, instead of after a fixed pause.
foreach ($try in 1..300) {
    if ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object Port -eq 6123) { break }
    Start-Sleep -Milliseconds 100
}
$wmReady = $startClock.ElapsedMilliseconds
# The window manager is told apart from its short-lived command line calls by its process id: a 32-bit
# process cannot read the path of a 64-bit one.
# A slow start, as right after a restart, is waited for.
foreach ($try in 1..60) {
    $wmIds = @(Get-CimInstance Win32_Process -Filter "Name='glazewm.exe'" | Where-Object ExecutablePath -notlike '*\cli\*' | ForEach-Object { [int]$_.ProcessId })
    if ($wmIds) { break }
    Start-Sleep -Milliseconds 500
}
Set-Content $session ([string](Get-GlazeIds))
function Test-Wm { [bool]($wmIds -and (Get-Process -Id $wmIds -ErrorAction SilentlyContinue | Where-Object ProcessName -eq 'glazewm')) }

if ($Balanced) { . (Join-Path $PSScriptRoot 'balanced.ps1') }
while (Test-Wm) { Start-Sleep 3 }
if (Get-Process Rainmeter -ErrorAction SilentlyContinue) { & $rm '!Quit'; . (Join-Path $PSScriptRoot 'core.ps1'); Clear-Positions }
& (Join-Path $PSScriptRoot 'recover.ps1')
