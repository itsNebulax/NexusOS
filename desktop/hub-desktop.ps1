# The Desktop page (workspaces, dock pins, automatic theme, clipboard) and the Notifications page. Dot-sourced by hub.ps1.
# Saved choices are picked up by a running desktop from this flag.
function Send-Settings($s) { Save-NexusSettings $s; Set-Content (Join-Path $PSScriptRoot 'settings.flag') '1' }
$script:pins = @()
function Get-PinName($pin) { if ($pin -is [string]) { @{ 'builtin:apps' = 'All apps'; 'builtin:files' = 'Files'; 'builtin:terminal' = 'Terminal'; 'builtin:tasks' = 'Task manager' }[$pin] } else { $pin.name } }
function Show-Pins($select = -1) {
    $ui.pinList.Items.Clear()
    foreach ($p in $script:pins) { $null = $ui.pinList.Items.Add((Get-PinName $p)) }
    $ui.pinList.SelectedIndex = $select
}
$script:spaceRows = @()
foreach ($n in '1', '2', '3', '4') {
    $row = New-Object Windows.Controls.StackPanel -Property @{ Orientation = 'Horizontal'; Margin = '0,0,0,6' }
    $null = $row.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $n; Width = 18; VerticalAlignment = 'Center' }))
    $name = New-Object Windows.Controls.TextBox -Property @{ Width = 130; MaxLength = 10; Margin = '0,0,8,0' }
    $icon = New-Object Windows.Controls.ComboBox -Property @{ Width = 100; Margin = '0,0,8,0' }
    $icon.ItemsSource = @('none') + @($workspaceIcons.Keys)
    $pick = New-Object Windows.Controls.Button -Property @{ Content = 'Wallpaper...'; Margin = '0,0,6,0' }
    $clear = New-Object Windows.Controls.Button -Property @{ Content = 'Clear'; Margin = '0,0,8,0' }
    $file = New-Object Windows.Controls.TextBlock -Property @{ VerticalAlignment = 'Center'; MaxWidth = 130; TextTrimming = 'CharacterEllipsis'; Opacity = 0.65 }
    foreach ($c in $name, $icon, $pick, $clear, $file) { $null = $row.Children.Add($c) }
    [Windows.Automation.AutomationProperties]::SetName($name, "workspace $n name")
    $entry = @{ n = $n; name = $name; icon = $icon; file = $file; wallpaper = '' }
    $pick.Tag = $entry; $clear.Tag = $entry
    $pick.Add_Click({ param($s) Try-Do {
        $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = 'Pictures|*.png;*.jpg;*.jpeg;*.bmp' }
        if ($d.ShowDialog()) { $s.Tag.wallpaper = $d.FileName; $s.Tag.file.Text = [IO.Path]::GetFileName($d.FileName) }
    } })
    $clear.Add_Click({ param($s) $s.Tag.wallpaper = ''; $s.Tag.file.Text = '' })
    $null = $ui.spaces.Children.Add($row)
    $script:spaceRows += $entry
}
function Show-DesktopPage {
    $s = Get-NexusSettings
    foreach ($e in $script:spaceRows) {
        $w = $s.workspaces.($e.n)
        $e.name.Text = $w.name; $e.icon.SelectedItem = $(if ($w.icon) { $w.icon } else { 'none' })
        $e.wallpaper = $w.wallpaper; $e.file.Text = $(if ($w.wallpaper) { [IO.Path]::GetFileName($w.wallpaper) })
    }
    $themes = @(Get-ChildItem $themeStore -Filter *.nexustheme -ErrorAction SilentlyContinue | ForEach-Object BaseName)
    $ui.lightTheme.ItemsSource = $themes; $ui.darkTheme.ItemsSource = $themes
    $ui.autoOn.IsChecked = $s.auto.on; $ui.lightTheme.SelectedItem = $s.auto.light; $ui.darkTheme.SelectedItem = $s.auto.dark
    $ui.clipOn.IsChecked = $s.clipboard
    $ui.clipTime.ItemsSource = @($clipTimes | ForEach-Object { "$_ minutes" }); $ui.clipTime.SelectedItem = "$($s.clipMinutes) minutes"
    $script:pins = @($s.pins); Show-Pins
    if (-not $ui.pinApp.ItemsSource) { $ui.pinApp.ItemsSource = @(Get-Apps) }
}
$ui.pinUp.Add_Click({ $i = $ui.pinList.SelectedIndex; if ($i -gt 0) { $p = @($script:pins); $p[$i - 1], $p[$i] = $p[$i], $p[$i - 1]; $script:pins = $p; Show-Pins ($i - 1) } })
$ui.pinDown.Add_Click({ $i = $ui.pinList.SelectedIndex; if ($i -ge 0 -and $i -lt $script:pins.Count - 1) { $p = @($script:pins); $p[$i + 1], $p[$i] = $p[$i], $p[$i + 1]; $script:pins = $p; Show-Pins ($i + 1) } })
$ui.pinRemove.Add_Click({ $i = $ui.pinList.SelectedIndex; if ($i -ge 0) { $k = 0; $script:pins = @($script:pins | Where-Object { $k++ -ne $i }); Show-Pins } })
$ui.pinAdd.Add_Click({ Try-Do {
    $app = $ui.pinApp.SelectedItem
    if (-not $app) { throw 'Pick an app first.' }
    if ($script:pins.Count -ge 8) { throw 'The dock holds 8 pins.' }
    if (@($script:pins | Where-Object { $_.id -eq $app.id }).Count) { throw 'That app is already pinned.' }
    $script:pins = @($script:pins) + @([pscustomobject]@{ id = $app.id; name = $app.name }); Show-Pins ($script:pins.Count - 1)
} })
$ui.saveDesktop.Add_Click({ Try-Do {
    $s = Get-NexusSettings
    foreach ($e in $script:spaceRows) {
        $w = $s.workspaces.($e.n)
        $w.name = $e.name.Text; $w.icon = [string]$e.icon.SelectedItem; $w.wallpaper = $e.wallpaper
    }
    $s.pins = @($script:pins)
    $s.auto.on = [bool]$ui.autoOn.IsChecked; $s.auto.light = [string]$ui.lightTheme.SelectedItem; $s.auto.dark = [string]$ui.darkTheme.SelectedItem
    $s.clipboard = [bool]$ui.clipOn.IsChecked
    $s.clipMinutes = [int](([string]$ui.clipTime.SelectedItem) -replace '\D', '')
    Send-Settings $s
    Say 'Saved.'
} })

# The history lives in the running desktop, which watches for this flag.
$ui.clipClear.Add_Click({ Try-Do { Set-Content (Join-Path $PSScriptRoot 'clip.flag') '1'; Say 'Clipboard history cleared.' } })
$ui.backupSave.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.SaveFileDialog -Property @{ Filter = 'NexusOS backup|*.nexusbackup'; FileName = 'nexusos-{0:yyyy-MM-dd}' -f (Get-Date) }
    if ($d.ShowDialog()) { Save-NexusBackup $d.FileName; Say 'Backup saved.' }
} })
$ui.backupLoad.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = 'NexusOS backup|*.nexusbackup' }
    if (-not $d.ShowDialog()) { return }
    if ([Windows.MessageBox]::Show('Replace your settings, theme, shortcuts and widgets with the ones in this backup? Your current setup is saved to the backups folder first.', 'NexusOS', 'YesNo', 'Warning', 'No') -ne 'Yes') { return }
    $done = Restore-NexusBackup $d.FileName @(Get-Apps | ForEach-Object id)
    & (Join-Path $PSScriptRoot 'skins.ps1')
    Set-Content (Join-Path $PSScriptRoot 'settings.flag') '1'
    Show-DesktopPage; Show-Theme (Get-Theme); Set-Accent (Get-Theme).accent
    if (Running Rainmeter) {
        Update-Skins { param($done) foreach ($n in $done.widgets) { Show-Widget $n }; Later 700 { param($p) Set-BackupPositions $p } $done.positions } $done
    } else { Set-BackupPositions $done.positions }
    if ($done.skipped) { Say "Restored, except: $($done.skipped -join '; '). Reopen the Hub to see the rest." -Problem } else { Say 'Restored. Reopen the Hub to see it on every page.' }
} })

# Read from Windows when the page opens, on another thread; nothing is stored.
$notifyCode = {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.UI.Notifications.Management.UserNotificationListener, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $null = [Windows.UI.Notifications.UserNotification, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    $operation = [Windows.UI.Notifications.Management.UserNotificationListener]::Current.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)
    $task = $asTask.MakeGenericMethod([Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]).Invoke($null, @($operation))
    if (-not $task.Wait(5000)) { throw 'Windows did not answer.' }
    foreach ($n in @($task.Result) | Sort-Object CreationTime -Descending | Select-Object -First 30) {
        $lines = @($n.Notification.Visual.GetBinding('ToastGeneric').GetTextElements() | ForEach-Object Text)
        [pscustomobject]@{ app = $n.AppInfo.DisplayInfo.DisplayName; time = $n.CreationTime.ToString('ddd HH:mm'); title = [string]$lines[0]; body = ($lines | Select-Object -Skip 1) -join ' ' }
    }
}
$script:reading = $null
function Show-Notifications {
    if ($script:reading) { return }
    $ui.notes.Items.Clear(); $null = $ui.notes.Items.Add('Reading...')
    $shell = [PowerShell]::Create().AddScript($notifyCode.ToString())
    $script:reading = @{ shell = $shell; run = $shell.BeginInvoke(); tries = 0 }
    Later 200 { Receive-Notifications }
}
function Receive-Notifications {
    $job = $script:reading
    if (-not $job.run.IsCompleted -and $job.tries++ -lt 30) { Later 200 { Receive-Notifications }; return }
    $ui.notes.Items.Clear()
    try {
        if (-not $job.run.IsCompleted) { throw 'Windows did not answer.' }
        $found = @($job.shell.EndInvoke($job.run))
        if ($job.shell.HadErrors -and -not $found) { throw 'Windows does not let NexusOS read notifications here.' }
        if (-not $found) { $null = $ui.notes.Items.Add('No notifications.') }
        foreach ($n in $found) {
            $card = New-Object Windows.Controls.StackPanel
            $null = $card.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = "$($n.app)   $($n.time)"; Opacity = 0.6; FontSize = 11 }))
            $null = $card.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $n.title; FontWeight = 'SemiBold'; TextWrapping = 'Wrap' }))
            $null = $card.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $n.body; TextWrapping = 'Wrap' }))
            $null = $ui.notes.Items.Add((New-Object Windows.Controls.ListBoxItem -Property @{ Content = $card; Padding = '10'; Margin = '0,0,0,5' }))
        }
    } catch { $null = $ui.notes.Items.Add($_.Exception.Message) }
    $job.shell.Dispose(); $script:reading = $null
}
$ui.openCenter.Add_Click({ Try-Do { Start-Process "$env:windir\explorer.exe" 'ms-actioncenter:' } })
