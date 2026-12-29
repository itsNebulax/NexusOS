# The shortcuts page: click a shortcut, press the new keys. Dot-sourced by hub.ps1.
$script:rows = $null; $script:recording = $null
$recordTimeout = New-Object Windows.Threading.DispatcherTimer
$recordTimeout.Interval = [TimeSpan]::FromSeconds(10)
$recordTimeout.Add_Tick({ Stop-Recording })

# Asks a running NexusOS to let the keys through: GlazeWM changes to a mode without its bindings and
# the guard releases the launcher key while the flag exists.
function Start-Recording($row, [bool]$append) {
    Stop-Recording
    $script:recording = @{ row = $row; append = $append }
    Set-Content $recordFlag $PID
    if (Running glazewm) { $null = & $glaze command wm-enable-binding-mode --name record }
    Show-Row $row 'Press keys...   (Esc cancels)'
    $ui.cancelKey.IsEnabled = $true
    $recordTimeout.Start()
}
function Stop-Recording {
    if (-not $script:recording) { return }
    $recordTimeout.Stop()
    $row = $script:recording.row
    $script:recording = $null
    Remove-Item $recordFlag -ErrorAction SilentlyContinue
    if (Running glazewm) { $null = & $glaze command wm-disable-binding-mode --name record }
    $ui.cancelKey.IsEnabled = $false
    Show-Row $row
}
function Show-Row($row, $prompt) {
    $row.chips.Children.Clear()
    $keys = if ($prompt) { @($prompt) } else { @($row.keys -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    foreach ($k in $keys) {
        $text = if ($prompt) { $k } else { ($k -split '\+' | ForEach-Object { $_.Substring(0, 1).ToUpper() + $_.Substring(1) }) -join ' + ' }
        $chip = New-Object Windows.Controls.Button -Property @{ Content = $text; Tag = $row; Padding = '10,3'; Margin = '6,0,0,0'; FontSize = 11 }
        if ($prompt) { $chip.BorderBrush = $res['Accent'] }
        [Windows.Automation.AutomationProperties]::SetName($chip, "record $($row.label)")
        $chip.Add_Click({ param($s) Try-Do { Start-Recording $s.Tag $false } })
        $null = $row.chips.Children.Add($chip)
    }
    if (-not $prompt) {
        $more = New-Object Windows.Controls.Button -Property @{ Content = '+'; Tag = $row; Padding = '8,3'; Margin = '6,0,0,0'; FontSize = 11; ToolTip = 'Add another shortcut' }
        [Windows.Automation.AutomationProperties]::SetName($more, "add $($row.label)")
        $more.Add_Click({ param($s) Try-Do { Start-Recording $s.Tag $true } })
        $null = $row.chips.Children.Add($more)
    }
}
function Show-Keys {
    if ($script:rows) { return }
    $names = @{ 'open explorer' = 'Open Explorer'; 'wm-toggle-pause' = 'Gaming mode'; 'close' = 'Close window'; 'wm-exit' = 'Exit NexusOS'; 'toggle-fullscreen' = 'Fullscreen'; 'toggle-floating --centered' = 'Float window'; 'toggle-tiling' = 'Tile window'; 'toggle-minimized' = 'Minimize'; 'wm-reload-config' = 'Reload configuration'; 'wm-redraw' = 'Redraw windows' }
    $script:rows = @(foreach ($s in Get-NexusShortcuts ([IO.File]::ReadAllText($yamlFile))) {
        $label = if ($names.ContainsKey($s.label)) { $names[$s.label] } else {
            $s.label -replace '^focus --direction', 'Focus' -replace '^move --direction', 'Move window' -replace '^move --workspace (\d).*', 'Send to workspace $1' -replace '^focus --workspace', 'Workspace' -replace '^resize --', 'Resize ' -replace '^move-workspace --direction', 'Move workspace' }
        $panel = New-Object Windows.Controls.DockPanel -Property @{ Margin = '12,5,8,5' }
        $chips = New-Object Windows.Controls.StackPanel -Property @{ Orientation = 'Horizontal' }
        [Windows.Controls.DockPanel]::SetDock($chips, 'Right')
        $null = $panel.Children.Add($chips)
        $null = $panel.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $label; VerticalAlignment = 'Center' }))
        $card = New-Object Windows.Controls.Border -Property @{ CornerRadius = 9; Margin = '0,0,0,5'; Child = $panel }
        $card.Background = $res['Card']
        $null = $ui.keys.Children.Add($card)
        $row = [pscustomobject]@{ label = $label; keys = $s.keys; chips = $chips }
        Show-Row $row
        $row
    })
}
$ui.cancelKey.Add_Click({ Stop-Recording })
$window.Add_Deactivated({ Stop-Recording })
$window.Add_PreviewKeyDown({ param($s, $e)
    if (-not $script:recording) { return }
    $e.Handled = $true
    $key = [string]$(if ($e.Key -eq 'System') { $e.SystemKey } else { $e.Key })
    if ($key -eq 'Escape') { Stop-Recording; return }
    if ($key -match 'Ctrl|Alt|Shift|Win') { return }
    $name = switch -regex ($key) {
        '^[A-Z]$' { $key.ToLower(); break }
        '^D[0-9]$' { $key.Substring(1); break }
        '^F([1-9]|1[0-2])$' { $key.ToLower(); break }
        '^(Return|Enter)$' { 'enter'; break }
        '^(Space|Tab|Left|Up|Down|Right)$' { $key.ToLower(); break }
    }
    if (-not $name) { Say "$key cannot be used in a shortcut." -Problem; return }
    $held = [string][Windows.Input.Keyboard]::Modifiers
    $mods = @(); if ($held -match 'Alt') { $mods += 'alt' }; if ($held -match 'Control') { $mods += 'ctrl' }; if ($held -match 'Shift') { $mods += 'shift' }; if ($held -match 'Windows') { $mods += 'win' }
    $combo = (@($mods) + $name) -join '+'
    $row = $script:recording.row
    $new = if ($script:recording.append) { "$($row.keys), $combo" } else { $combo }
    Try-Do {
        # Checked against every other action before it is accepted.
        $null = Test-NexusKeys @($script:rows | ForEach-Object { if ($_ -eq $row) { $new } else { $_.keys } })
        $row.keys = $new
        Say "$($row.label): $combo. Save to keep it."
    }
    Stop-Recording
})
function Save-Keys {
    $old = [IO.File]::ReadAllText($yamlFile)
    $new = Set-NexusShortcuts $old @($script:rows | ForEach-Object keys)
    [IO.File]::WriteAllText("$yamlFile.bak", $old)
    [IO.File]::WriteAllText($yamlFile, $new)
    try { Update-Wm } catch { [IO.File]::WriteAllText($yamlFile, $old); Update-Wm; throw }
    # Balanced mode registers the launcher key itself and re-reads it on this flag.
    Set-Content (Join-Path $PSScriptRoot 'refresh.flag') '1'
}
$ui.saveKeys.Add_Click({ Try-Do { Stop-Recording; Save-Keys; Say 'Shortcuts saved.' } })
