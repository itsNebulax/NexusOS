# Normal and emergency exit.
$cli = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
# The taskbar comes back first; everything else can take its time.
& (Join-Path $PSScriptRoot 'taskbar.ps1') -Show | Out-Null
if (Get-Process glazewm -ErrorAction SilentlyContinue) {
    & $cli command wm-exit | Out-Null
    # Carry on as soon as it has gone, waiting 3 s at most.
    foreach ($try in 1..30) { if (-not (Get-Process glazewm -ErrorAction SilentlyContinue | Where-Object Path -notlike '*\cli\*')) { break }; Start-Sleep -Milliseconds 100 }
}
Get-Process zebar -ErrorAction SilentlyContinue | Stop-Process
$rm = Join-Path $PSScriptRoot '..\rainmeter\Rainmeter.exe'
if (Get-Process Rainmeter -ErrorAction SilentlyContinue) {
    & $rm '!Quit'
    . (Join-Path $PSScriptRoot 'core.ps1'); Clear-Positions
}
& (Join-Path $PSScriptRoot 'recover.ps1')
