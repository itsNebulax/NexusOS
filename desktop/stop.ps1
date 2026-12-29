# Normal and emergency exit.
$cli = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
# The taskbar comes back first; everything else can take its time.
& (Join-Path $PSScriptRoot 'taskbar.ps1') -Show | Out-Null
# Only what NexusOS started is closed: a GlazeWM or Rainmeter of your own is left alone.
$note = "$(Get-Content (Join-Path $PSScriptRoot 'session.txt') -ErrorAction SilentlyContinue)".Split(' ')
if (Get-CimInstance Win32_Process -Filter "Name='glazewm.exe'" | Where-Object { $note -contains "$($_.ProcessId):$($_.CreationDate.Ticks)" }) {
    & $cli command wm-exit | Out-Null
    # Carry on as soon as it has gone, waiting 3 s at most.
    foreach ($try in 1..30) { if (-not (Get-Process glazewm -ErrorAction SilentlyContinue | Where-Object Path -notlike '*\cli\*')) { break }; Start-Sleep -Milliseconds 100 }
}
$rm = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\rainmeter\Rainmeter.exe'))
if (Get-CimInstance Win32_Process -Filter "Name='Rainmeter.exe'" | Where-Object ExecutablePath -eq $rm) {
    & $rm '!Quit'
    . (Join-Path $PSScriptRoot 'core.ps1'); Clear-Positions
}
& (Join-Path $PSScriptRoot 'recover.ps1')
