# Ctrl+Alt+Shift+Q stops NexusOS even if its own shortcuts are stuck. "-Remove" undoes it.
param([switch]$Remove)
$link = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Exit NexusOS.lnk'
# -Remove only deletes the shortcut that points at this copy, not another copy's.
if ($Remove) {
    if ((Test-Path $link) -and (New-Object -ComObject WScript.Shell).CreateShortcut($link).Arguments.Contains((Join-Path $PSScriptRoot 'stop.ps1'))) { Remove-Item $link }
    return
}
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
$s.TargetPath = 'powershell.exe'
$s.Arguments = '-NoProfile -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + (Join-Path $PSScriptRoot 'stop.ps1') + '"'
$s.Hotkey = 'CTRL+ALT+SHIFT+Q'
$s.Save()
"Created $link"
