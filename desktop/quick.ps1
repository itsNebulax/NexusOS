# Quick settings panel, dot-sourced by balanced.ps1. Built when opened and thrown away when closed.
. (Join-Path $PSScriptRoot 'notify.ps1')
$script:panel = $null
$script:panelClosed = [DateTime]::MinValue

# Windows' own volume control, compiled the first time the panel opens.
function Initialize-Audio {
    if ('Nexus.Audio' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Nexus {
    [Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IEndpointVolume {
        int a(); int b(); int c(); int d();
        int SetScalar(float level, ref Guid context); int e(); int GetScalar(out float level);
        int f(); int g(); int h(); int i();
        int SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, ref Guid context); int GetMute(out bool mute);
    }
    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevice { int Activate(ref Guid id, int context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object result); }
    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDevices { int a(); int GetDefault(int flow, int role, out IDevice device); }
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DeviceList { }
    public static class Audio {
        static IEndpointVolume Open() {
            IDevice device; object result; Guid id = typeof(IEndpointVolume).GUID;
            Marshal.ThrowExceptionForHR(((IDevices)new DeviceList()).GetDefault(0, 1, out device));
            Marshal.ThrowExceptionForHR(device.Activate(ref id, 23, IntPtr.Zero, out result));
            return (IEndpointVolume)result;
        }
        public static float Level {
            get { float v; Marshal.ThrowExceptionForHR(Open().GetScalar(out v)); return v; }
            set { Guid none = Guid.Empty; Marshal.ThrowExceptionForHR(Open().SetScalar(value, ref none)); }
        }
        public static bool Mute {
            get { bool m; Marshal.ThrowExceptionForHR(Open().GetMute(out m)); return m; }
            set { Guid none = Guid.Empty; Marshal.ThrowExceptionForHR(Open().SetMute(value, ref none)); }
        }
    }
}
'@
}

# The latest three, fetched after the panel is up so it never waits for them.
$script:noteRead = $null
$noteTimer = New-Object Windows.Threading.DispatcherTimer
$noteTimer.Interval = [TimeSpan]::FromMilliseconds(100)
$noteTimer.Add_Tick({
    $job = $script:noteRead
    if (-not $job.run.IsCompleted -and $job.tries++ -lt 60) { return }
    $noteTimer.Stop(); $script:noteRead = $null
    $lines = @()
    try {
        if (-not $job.run.IsCompleted) { throw 'no answer' }
        $lines = @($job.shell.EndInvoke($job.run) | Select-Object -First 3 | ForEach-Object { (@($_.app, $_.title) | Where-Object { $_ }) -join ': ' })
        if (-not $lines) { $lines = @('None') }
    } catch { $lines = @('Not available') }
    $job.shell.Runspace.Dispose(); $job.shell.Dispose()
    if (-not $script:panel) { return }
    $script:quick.latest.Children.Clear()
    foreach ($line in $lines) { $null = $script:quick.latest.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $line; TextTrimming = 'CharacterEllipsis'; FontSize = 12 })) }
})
function Start-NoteRead {
    if ($script:noteRead) { return }
    $shell = [powershell]::Create().AddScript($notifyCode.ToString())
    $script:noteRead = @{ shell = $shell; run = $shell.BeginInvoke(); tries = 0 }
    $noteTimer.Start()
}

function Show-QuickPanel {
    # The bar button also closes it.
    if ($script:panel) { $script:panel.Close(); return }
    # Clicking the button takes the focus first, which already closed it; that click must not reopen it.
    if (([DateTime]::UtcNow - $script:panelClosed).TotalMilliseconds -lt 400) { return }
    $panel = [Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="NexusOS Menu" Width="320" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
    ShowInTaskbar="False" Topmost="True" ResizeMode="NoResize" WindowStartupLocation="Manual" FontFamily="Segoe UI">
  <Border CornerRadius="14" Background="#F5110F19" BorderBrush="#3A3550" BorderThickness="1" Padding="16,12,16,16">
    <StackPanel>
      <TextBlock Text="Quick settings" FontSize="15" FontWeight="SemiBold"/>
      <TextBlock Name="volumeLabel" Text="Volume" Margin="0,12,0,2" Opacity="0.65"/>
      <DockPanel><Button Name="mute" Content="Mute" DockPanel.Dock="Right" Margin="10,0,0,0" MinWidth="72"/><Slider Name="volume" Maximum="100" VerticalAlignment="Center"/></DockPanel>
      <StackPanel Name="screen"><TextBlock Text="Brightness" Margin="0,10,0,2" Opacity="0.65"/><Slider Name="bright" Minimum="5" Maximum="100"/></StackPanel>
      <TextBlock Name="net" Margin="0,10,0,4" Opacity="0.65" TextWrapping="Wrap"/>
      <WrapPanel Name="pages"/>
      <TextBlock Text="Theme" Margin="0,10,0,0" Opacity="0.65"/>
      <WrapPanel Name="themes"/>
      <TextBlock Text="Latest notifications" Margin="0,10,0,0" Opacity="0.65"/>
      <StackPanel Name="latest"><TextBlock Text="Reading..." Opacity="0.65"/></StackPanel>
      <TextBlock Name="powerLabel" Margin="0,10,0,0" Opacity="0.65"/>
      <WrapPanel><Button Name="saver"/><Button Name="gaming" Content="Gaming mode"/><Button Name="taskbar"/></WrapPanel>
      <TextBlock Name="clipLabel" Margin="0,10,0,0" Opacity="0.65"/>
      <WrapPanel><Button Name="forget" Content="Clear clipboard history"/><Button Name="hubButton" Content="Open Hub"/></WrapPanel>
    </StackPanel>
  </Border>
</Window>
'@)
    $panel.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui.xaml'))))
    $p = @{}
    foreach ($n in 'volumeLabel', 'mute', 'volume', 'screen', 'bright', 'net', 'pages', 'themes', 'clipLabel', 'forget', 'hubButton', 'powerLabel', 'saver', 'gaming', 'taskbar', 'latest') { $p[$n] = $panel.FindName($n) }
    $script:quick = $p

    try {
        Initialize-Audio
        $p.volume.Value = [Math]::Round([Nexus.Audio]::Level * 100.0)
        if ([Nexus.Audio]::Mute) { $p.mute.Content = 'Unmute' }
        $p.volume.Add_ValueChanged({ try { [Nexus.Audio]::Level = [float]($script:quick.volume.Value / 100.0) } catch { } })
        $p.mute.Add_Click({ try { [Nexus.Audio]::Mute = -not [Nexus.Audio]::Mute; $script:quick.mute.Content = $(if ([Nexus.Audio]::Mute) { 'Unmute' } else { 'Mute' }) } catch { } })
    } catch {
        Write-Trace "volume: $($_.Exception.Message)"
        $p.volumeLabel.Text = 'Volume: not available'; $p.volume.IsEnabled = $false; $p.mute.IsEnabled = $false
    }

    foreach ($page in @(@('Wi-Fi', 'ms-settings:network-wifi'), @('Bluetooth', 'ms-settings:bluetooth'), @('Display', 'ms-settings:display'), @('Power', 'ms-settings:powersleep'), @('Notifications', 'ms-actioncenter:'))) {
        $button = New-Object Windows.Controls.Button -Property @{ Content = $page[0]; Tag = $page[1] }
        $button.Add_Click({ param($s) Start-Process "$env:windir\explorer.exe" ([string]$s.Tag); if ($script:panel) { $script:panel.Close() } })
        $null = $p.pages.Children.Add($button)
    }
    foreach ($file in Get-ChildItem $themeStore -Filter *.nexustheme -ErrorAction SilentlyContinue) {
        $button = New-Object Windows.Controls.Button -Property @{ Content = $file.BaseName; Tag = $file.FullName }
        $button.Add_Click({ param($s)
            try { $null = Set-ThemeFiles (Read-Limited ([string]$s.Tag)); Update-Skin } catch { Write-Trace "theme: $($_.Exception.Message)" }
            if ($script:panel) { $script:panel.Close() }
        })
        $null = $p.themes.Children.Add($button)
    }
    $power = [Windows.Forms.SystemInformation]::PowerStatus
    $p.powerLabel.Text = 'Battery {0:P0}, {1}' -f $power.BatteryLifePercent, $(if ($power.PowerLineStatus -eq 'Offline') { 'not charging' } else { 'plugged in' })
    $p.saver.Content = "Saver: $($script:settings.saver)"
    $p.saver.ToolTip = 'Auto: no animations on battery or when the PC is busy. On: also hides the desktop widgets.'
    $p.saver.Add_Click({
        $s = Get-NexusSettings
        $s.saver = @{ auto = 'on'; on = 'off'; off = 'auto' }[$s.saver]
        Save-NexusSettings $s; $script:settings = Get-NexusSettings
        $script:quick.saver.Content = "Saver: $($s.saver)"; $script:powerDue = $true
    })
    $p.gaming.ToolTip = 'Pauses NexusOS and shows the taskbar. Alt+Shift+G brings it back.'
    $p.gaming.Add_Click({ if ($script:panel) { $script:panel.Close() }; $null = Invoke-Wm 'command wm-toggle-pause' })
    # Tray icons (Wi-Fi, battery, running apps) live in the Windows taskbar, which NexusOS hides.
    $p.taskbar.Content = if ($script:taskbarShown) { 'Hide taskbar' } else { 'Show taskbar' }
    $p.taskbar.Add_Click({
        # Closed first: showing the taskbar takes the focus, which would close the panel half way through this.
        if ($script:panel) { $script:panel.Close() }
        $script:taskbarShown = -not $script:taskbarShown
        # The dock would sit on top of the tray icons.
        Send-Bang $(if ($script:taskbarShown) { '[!Hide NexusOS\Dock]' } else { '[!Show NexusOS\Dock]' })
        $null = if ($script:taskbarShown) { & (Join-Path $PSScriptRoot 'taskbar.ps1') -Show } else { & (Join-Path $PSScriptRoot 'taskbar.ps1') }
    })
    Remove-OldClips
    $p.clipLabel.Text = if ($script:settings.clipboard) { "Clipboard history: $($clips.Count) kept" } else { 'Clipboard history is off' }
    $p.forget.IsEnabled = $clips.Count -gt 0
    $p.forget.Add_Click({ Clear-Clips; $script:quick.forget.IsEnabled = $false; $script:quick.clipLabel.Text = 'Clipboard history: 0 kept' })
    $p.hubButton.Add_Click({ $script:panel.Close(); Open-Hub })
    $p.screen.Visibility = 'Collapsed'

    $area = (Get-ActiveScreen).WorkingArea; $unit = Get-UnitScale
    $panel.Left = $area.Right * $unit - $panel.Width - 8; $panel.Top = $area.Y * $unit + 44
    $panel.Add_Deactivated({ param($s) if ($s.IsVisible) { try { $s.Close() } catch { } } })
    $panel.Add_PreviewKeyDown({ param($s, $e) if ($e.Key -eq 'Escape') { $s.Close() } })
    $panel.Add_Closed({ $script:panel = $null; $script:panelClosed = [DateTime]::UtcNow })
    $script:panel = $panel
    $panel.Show(); $null = $panel.Activate()
    Start-NoteRead

    # Brightness and network take a moment to read, so the panel is up first.
    $panel.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, [Action]{
        if (-not $script:panel) { return }
        $lines = foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($n.OperationalStatus -eq 'Up' -and $n.NetworkInterfaceType -ne 'Loopback' -and $n.Name -notlike 'vEthernet*') { "$($n.Name): connected" }
        }
        $script:quick.net.Text = if ($lines) { $lines -join ', ' } else { 'Not connected' }
        # Only laptop panels report brightness.
        $now = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $now) { return }
        $script:quick.bright.Value = $now.CurrentBrightness
        $script:quick.screen.Visibility = 'Visible'
        # Applied when the slider is let go or clicked, not for every step.
        $script:quick.bright.Add_PreviewMouseLeftButtonUp({
            try {
                $methods = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction Stop | Select-Object -First 1
                $null = Invoke-CimMethod -InputObject $methods -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]1; Brightness = [byte]$script:quick.bright.Value }
            } catch { Write-Trace "brightness: $($_.Exception.Message)" }
        })
    }) | Out-Null
}
