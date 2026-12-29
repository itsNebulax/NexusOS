# Quick settings page. Read when opened; nothing is watched in the background. Dot-sourced by hub.ps1.
foreach ($page in @(@('Sound', 'ms-settings:sound'), @('Display', 'ms-settings:display'), @('Network', 'ms-settings:network-status'), @('Bluetooth', 'ms-settings:bluetooth'), @('Notifications', 'ms-actioncenter:'), @('Clipboard history', 'ms-settings:clipboard'), @('Night light', 'ms-settings:nightlight'), @('Power', 'ms-settings:powersleep'))) {
    $button = New-Object Windows.Controls.Button -Property @{ Content = $page[0]; Tag = $page[1] }
    $button.Add_Click({ param($s) Try-Do { Start-Process "$env:windir\explorer.exe" ([string]$s.Tag) } })
    $null = $ui.pages.Children.Add($button)
}
function Show-Quick {
    # Only laptop panels report brightness.
    $now = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue | Select-Object -First 1
    $ui.bright.IsEnabled = [bool]$now
    if ($now) { $script:settingBright = $true; $ui.bright.Value = $now.CurrentBrightness; $script:settingBright = $false }
    $lines = foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($n.OperationalStatus -eq 'Up' -and $n.NetworkInterfaceType -ne 'Loopback') { '{0}: connected, {1:N0} Mbit/s' -f $n.Name, ($n.Speed / 1e6) }
    }
    $ui.net.Text = if ($lines) { $lines -join [Environment]::NewLine } else { 'Not connected.' }
}
# Applied shortly after the slider stops, not for every step.
$brightTimer = New-Object Windows.Threading.DispatcherTimer
$brightTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$brightTimer.Add_Tick({
    $brightTimer.Stop()
    Try-Do {
        $panel = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction Stop | Select-Object -First 1
        $null = Invoke-CimMethod -InputObject $panel -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]1; Brightness = [byte]$ui.bright.Value }
    }
})
$ui.bright.Add_ValueChanged({ if (-not $script:settingBright) { $brightTimer.Stop(); $brightTimer.Start() } })
