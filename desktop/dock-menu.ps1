# The menu for a dock icon, dot-sourced by balanced.ps1. Right-click used to close the window at once.
$script:menu = $null
# Each entry is a label and what to do when it is clicked.
function Show-Menu($entries) {
    if ($script:menu) { $script:menu.Close() }
    $menu = New-Object Windows.Window -Property @{ Title = 'NexusOS Menu'; WindowStyle = 'None'; AllowsTransparency = $true; Background = [Windows.Media.Brushes]::Transparent; ShowInTaskbar = $false; Topmost = $true; SizeToContent = 'WidthAndHeight'; ResizeMode = 'NoResize' }
    $stack = New-Object Windows.Controls.StackPanel -Property @{ Width = 160 }
    foreach ($entry in $entries) {
        $row = New-Object Windows.Controls.Label -Property @{ Content = $entry[0]; Tag = $entry[1]; Padding = '14,7'; Foreground = [Windows.Media.Brushes]::White; Background = [Windows.Media.Brushes]::Transparent; Cursor = 'Hand' }
        $row.Add_MouseEnter({ param($s) $s.Background = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb(40, 255, 255, 255)) })
        $row.Add_MouseLeave({ param($s) $s.Background = [Windows.Media.Brushes]::Transparent })
        $row.Add_MouseLeftButtonUp({ param($s) $script:menu.Close(); $job = $s.Tag; & $job[0] $job[1] })
        $null = $stack.Children.Add($row)
    }
    $menu.Content = New-Object Windows.Controls.Border -Property @{ CornerRadius = 10; Padding = '0,5'; Child = $stack; BorderThickness = 1
        Background = (New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb(245, 17, 15, 25))); BorderBrush = (New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(58, 53, 80))) }
    # Just above the dock, where the pointer is.
    $pointer = [Windows.Forms.Cursor]::Position
    $menu.WindowStartupLocation = 'Manual'; $unit = Get-UnitScale; $menu.Left = $pointer.X * $unit - 75; $menu.Top = [Windows.Forms.Screen]::PrimaryScreen.Bounds.Height * $unit - 68 - 34 * @($entries).Count
    $menu.Add_Deactivated({ param($s) if ($s.IsVisible) { try { $s.Close() } catch { } } })
    $menu.Add_PreviewKeyDown({ param($s, $e) if ($e.Key -eq 'Escape') { $s.Close() } })
    # In case it never gets the keyboard, it does not stay forever.
    $expire = New-Object Windows.Threading.DispatcherTimer
    $expire.Interval = [TimeSpan]::FromSeconds(8); $expire.Tag = $menu
    $expire.Add_Tick({ param($s) $s.Stop(); if ($s.Tag.IsVisible) { try { $s.Tag.Close() } catch { } } })
    $script:menu = $menu
    $menu.Show(); $null = $menu.Activate(); $expire.Start()
}

# Which installed app a running window belongs to: the one whose icon is filed under the process name.
function Find-App($process) {
    $key = $process.ToLower() -replace '[^a-z0-9]', ''
    $icon = $index.icons.$key
    if (-not $icon) { return }
    $found = @($index.apps | Where-Object icon -eq $icon)
    if ($found.Count -eq 1) { $found[0] }
}
function Save-Pins($pins) {
    $s = Get-NexusSettings; $s.pins = @($pins); Save-NexusSettings $s
    Update-Settings; Update-Bar
}
# A minimized window has to be brought back first: focusing it alone does nothing.
function Show-Window($id) {
    if ($id -notmatch '^[0-9a-f-]{36}$') { return }
    $window = (Invoke-Wm 'query windows').windows | Where-Object id -eq $id
    if ($window.state.type -eq 'minimized') { $null = Invoke-Wm "command --id $id toggle-minimized" }
    $null = Invoke-Wm "command focus --container-id $id"
}
function Show-DockMenu($id) {
    if ($id -notmatch '^[0-9a-f-]{36}$') { return }
    $run = { param($line) Start-Process $cli -ArgumentList $line -WindowStyle Hidden }
    $entries = @(@('Switch to', @({ param($w) Show-Window $w }, $id)), @('Minimize', @($run, "command --id $id set-minimized")))
    $window = (Invoke-Wm 'query windows').windows | Where-Object id -eq $id
    $app = if ($window) { Find-App $window.processName }
    if ($app -and @($script:settings.pins | Where-Object { $_.id -eq $app.id }).Count -eq 0 -and @($script:settings.pins).Count -lt 8) {
        $entries += , @('Pin to dock', @({ param($a) Save-Pins (@($script:settings.pins) + @([pscustomobject]@{ id = $a.id; name = $a.name })) }, $app))
    }
    # Store apps share one host process, so a rule for it would float them all.
    if ($window -and $window.processName -ne 'ApplicationFrameHost') {
        $floating = @($script:settings.float) -contains $window.processName
        $entries += , @($(if ($floating) { 'Tile this app' } else { 'Always float' }), @({ param($w) Set-AppFloat $w.processName $w.id }, $window))
    }
    $entries += , @('Close window', @($run, "command --id $id close"))
    Show-Menu $entries
}
# Kept in the settings and written into the window manager's rules; the window in question changes at once.
function Set-AppFloat($process, $id) {
    $s = Get-NexusSettings
    $floating = @($s.float) -contains $process
    $s.float = @(if ($floating) { @($s.float) | Where-Object { $_ -ne $process } } else { @($s.float) + $process })
    Save-NexusSettings $s
    $script:settings = Get-NexusSettings
    Update-Wm
    $null = Invoke-Wm "command --id $id $(if ($floating) { 'set-tiling' } else { 'set-floating --centered' })"
}
function Move-Pin($move) {
    $pins = @($script:settings.pins); $from, $to = $move
    if ($to -lt 0 -or $to -ge $pins.Count) { return }
    $pins[$from], $pins[$to] = $pins[$to], $pins[$from]
    Save-Pins $pins
}
function Show-PinMenu([int]$i) {
    if ($i -ge @($script:settings.pins).Count) { return }
    $entries = @()
    if ($i -gt 0) { $entries += , @('Move left', @({ param($m) Move-Pin $m }, @($i, ($i - 1)))) }
    if ($i -lt @($script:settings.pins).Count - 1) { $entries += , @('Move right', @({ param($m) Move-Pin $m }, @($i, ($i + 1)))) }
    $entries += , @('Unpin', @({ param($n) $k = 0; Save-Pins @($script:settings.pins | Where-Object { $k++ -ne $n }) }, $i))
    Show-Menu $entries
}
