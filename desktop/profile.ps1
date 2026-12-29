# Battery saver and load: what NexusOS itself does less of. Dot-sourced by balanced.ps1. Nothing about Windows
# or other programs is changed.
Add-Type -Name Load -Namespace Nexus -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool GetSystemTimes(out long idle, out long kernel, out long user);'
$script:cpuLast = $null
$script:hot = 0
$script:busyPc = $false
$script:saver = $false

# Share of processor time in use since the last call, 0 to 100.
function Get-Load {
    $idle = [long]0; $kernel = [long]0; $user = [long]0
    if (-not [Nexus.Load]::GetSystemTimes([ref]$idle, [ref]$kernel, [ref]$user)) { return 0 }
    $now = $idle, ($kernel + $user)
    $share = 0
    if ($script:cpuLast -and $now[1] -gt $script:cpuLast[1]) { $share = 100 * (1 - ($now[0] - $script:cpuLast[0]) / ($now[1] - $script:cpuLast[1])) }
    $script:cpuLast = $now
    $share
}
# Busy after three high readings in a row, calm again only well below that, so it does not flap.
function Update-Load($share) {
    if ($share -gt 85) { $script:hot++ } else { $script:hot = 0 }
    if ($script:hot -ge 3) { $script:busyPc = $true } elseif ($share -lt 60) { $script:busyPc = $false }
}
# 'auto' saves on battery or when the PC is busy; 'on' also hides the desktop widgets.
function Test-Saver($mode, $onBattery, $busy) { $mode -eq 'on' -or ($mode -eq 'auto' -and ($onBattery -or $busy)) }

function Update-Profile {
    $battery = [Windows.Forms.SystemInformation]::PowerStatus.PowerLineStatus -eq 'Offline'
    $saver = Test-Saver $script:settings.saver $battery $script:busyPc
    $hide = $script:settings.saver -eq 'on'
    if ($saver -ne $script:saver) {
        $script:saver = $saver
        Write-Trace "saver $saver"
    }
    if ($hide -ne $script:widgetsHidden) { $script:widgetsHidden = $hide; Send-Bang $(if ($hide) { '[!HideGroup Widgets]' } else { '[!ShowGroup Widgets]' }) }
}
$script:widgetsHidden = $false
