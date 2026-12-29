# The widget editor page: a scaled copy of the desktop where widgets are dragged around. Dot-sourced by hub.ps1.
$builtin = [ordered]@{ Clock = 176, 82; System = 176, 150; Volume = 176, 54 }
$screen = [Windows.SystemParameters]::PrimaryScreenWidth, [Windows.SystemParameters]::PrimaryScreenHeight
$ui.desk.Width = $screen[0]; $ui.desk.Height = $screen[1]
$ui.format.ItemsSource = @($formats.Keys); $ui.format.SelectedIndex = 0
$script:picked = $null; $script:held = $null

# A stand-in drawn like the real skin, in the current theme.
function New-Face($title, $type) {
    $t = Get-Theme
    $face = New-Object Windows.Controls.StackPanel -Property @{ Margin = '12,6,10,4' }
    function Line($value, $size, $color) { $null = $face.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $value; FontSize = $size; Foreground = (Brush $color) })) }
    switch ($type) {
        'Clock' { Line (Get-Date -Format 'HH:mm') 32 $t.accent; Line (Get-Date -Format 'ddd, d MMMM') 12 '147,143,168' }
        'System' {
            Line 'CPU' 12 '147,143,168'
            $null = $face.Children.Add((New-Object Windows.Shapes.Polyline -Property @{ Points = [Windows.Media.PointCollection]::Parse('0,30 30,26 60,32 90,14 120,22 150,8'); Stroke = (Brush $t.accent); StrokeThickness = 1.5; Height = 40 }))
            Line 'Memory' 12 '147,143,168'
            $null = $face.Children.Add((New-Object Windows.Shapes.Rectangle -Property @{ Width = 110; Height = 5; HorizontalAlignment = 'Left'; Fill = (Brush $t.accent); Margin = '0,4,0,10' }))
            Line 'Down / Up' 12 $t.text
        }
        'Volume' { Line 'Volume' 12 '147,143,168'; Line '  -        mute        +' 14 $t.text }
        default { Line $title 12 '147,143,168'; Line @{ text = 'Your text'; clock = (Get-Date -Format 'HH:mm'); cpu = '12%'; memory = '5.9 GB'; network = 'Down 1 kB/s'; shortcut = 'Open' }[[string]$type] 18 $t.accent }
    }
    $face
}
function Add-Tile($title, $skin, $custom, $w, $h, $x, $y, $type) {
    $scale = Get-SkinScale $skin
    $face = New-Face $title $type
    $face.LayoutTransform = New-Object Windows.Media.ScaleTransform($scale, $scale)
    $tile = New-Object Windows.Controls.Border -Property @{ Width = $w * $scale; Height = $h * $scale; CornerRadius = 12; BorderThickness = 2; Child = $face; Cursor = 'SizeAll' }
    $tile.Background = $res['Card']; $tile.BorderBrush = $res['Line']
    $tile.Tag = [pscustomobject]@{ skin = $skin; name = $custom }
    [Windows.Automation.AutomationProperties]::SetName($tile, $title)
    [Windows.Controls.Canvas]::SetLeft($tile, $x); [Windows.Controls.Canvas]::SetTop($tile, $y)
    $tile.Add_MouseLeftButtonDown({ param($s, $e)
        if ($script:picked) { $script:picked.BorderBrush = $res['Line'] }
        $script:picked = $s; $s.BorderBrush = $res['Accent']
        $script:settingSize = $true; $ui.size.IsEnabled = $true; $ui.size.SelectedIndex = [array]::IndexOf($widgetSizes, (Get-SkinScale $s.Tag.skin)); $script:settingSize = $false
        $script:held = $e.GetPosition($s)
        $script:before = [int][Windows.Controls.Canvas]::GetLeft($s), [int][Windows.Controls.Canvas]::GetTop($s)
        $null = $s.CaptureMouse(); $e.Handled = $true
    })
    $tile.Add_MouseMove({ param($s, $e)
        if (-not $s.IsMouseCaptured) { return }
        $p = $e.GetPosition($ui.desk)
        $x = [Math]::Max(0.0, [Math]::Min([double]($screen[0] - $s.Width), [double]($p.X - $script:held.X)))
        $y = [Math]::Max(0.0, [Math]::Min([double]($screen[1] - $s.Height), [double]($p.Y - $script:held.Y)))
        [Windows.Controls.Canvas]::SetLeft($s, (Find-Snap $s $x 0)); [Windows.Controls.Canvas]::SetTop($s, (Find-Snap $s $y 1))
    })
    $tile.Add_MouseLeftButtonUp({ param($s, $e)
        if (-not $s.IsMouseCaptured) { return }
        $s.ReleaseMouseCapture()
        foreach ($g in $script:guides) { $g.Visibility = 'Collapsed' }
        $after = [int][Windows.Controls.Canvas]::GetLeft($s), [int][Windows.Controls.Canvas]::GetTop($s)
        if ("$after" -eq "$script:before") { return }
        Try-Do {
            Set-SkinPosition $s.Tag.skin $after[0] $after[1]
            $script:undo.Push(@{ skin = $s.Tag.skin; from = $script:before; to = $after }); $script:redo.Clear(); Show-History
        }
    })
    $null = $ui.desk.Children.Add($tile)
}
# ---- snapping: edges line up with the screen margins and other widgets, and a guide shows which.
function Find-Snap($moving, [double]$value, [int]$axis) {
    $size = if ($axis -eq 0) { $moving.Width } else { $moving.Height }
    $lines = @(8.0, [double]($screen[$axis] - 8), [double]($screen[$axis] / 2))
    if ($axis -eq 1) { $lines += 41.0, [double]($screen[1] - 68) }
    foreach ($other in $ui.desk.Children) {
        if ($other -eq $moving -or $other -isnot [Windows.Controls.Border]) { continue }
        if ($axis -eq 0) { $start = [Windows.Controls.Canvas]::GetLeft($other); $length = $other.Width } else { $start = [Windows.Controls.Canvas]::GetTop($other); $length = $other.Height }
        $lines += [double]$start, [double]($start + $length), [double]($start + $length + 8), [double]($start - 8)
    }
    foreach ($line in $lines) {
        foreach ($offset in 0.0, $size, ($size / 2)) {
            if ([Math]::Abs($value + $offset - $line) -le 10.0) {
                $guide = $script:guides[$axis]
                if ($axis -eq 0) { $guide.X1 = $line; $guide.X2 = $line } else { $guide.Y1 = $line; $guide.Y2 = $line }
                $guide.Visibility = 'Visible'
                return $line - $offset
            }
        }
    }
    $script:guides[$axis].Visibility = 'Collapsed'
    $value
}
# ---- undo and redo of moves
$script:undo = New-Object Collections.Stack; $script:redo = New-Object Collections.Stack
function Show-History { $ui.undo.IsEnabled = $script:undo.Count -gt 0; $ui.redo.IsEnabled = $script:redo.Count -gt 0 }
function Step-History($from, $to, $end) {
    if (-not $from.Count) { return }
    $move = $from.Pop()
    $to.Push($move); Show-History
    if ($move.size) {
        Set-WidgetSize $move.skin $move[$end]
        Later 1200 { param($m) Set-SkinPosition $m.skin $m.at[0] $m.at[1]; Later 250 { Show-Desk } } $move
        return
    }
    Set-SkinPosition $move.skin $move[$end][0] $move[$end][1]
    Later 250 { Show-Desk }
}
$ui.undo.Add_Click({ Try-Do { Step-History $script:undo $script:redo 'from' } })
$ui.redo.Add_Click({ Try-Do { Step-History $script:redo $script:undo 'to' } })
$window.Add_PreviewKeyDown({ param($s, $e)
    if ($script:recording -or [string]$ui.tabs.SelectedItem.Header -ne 'Widgets' -or [string][Windows.Input.Keyboard]::Modifiers -ne 'Control') { return }
    if ($e.Key -eq 'Z') { $e.Handled = $true; Try-Do { Step-History $script:undo $script:redo 'from' } }
    if ($e.Key -eq 'Y') { $e.Handled = $true; Try-Do { Step-History $script:redo $script:undo 'to' } }
})
# Writes the size and has the skins drawn again: by the running desktop, or here when it is stopped.
function Set-WidgetSize($skin, [double]$scale) {
    $s = Get-NexusSettings
    $sizes = [ordered]@{}; foreach ($p in $s.scale.PSObject.Properties) { $sizes[$p.Name] = $p.Value }
    $sizes[$skin] = $scale; $s.scale = [pscustomobject]$sizes
    Send-Settings $s
    if (Running Rainmeter) { Later 900 { Show-Desk } } else { & (Join-Path $PSScriptRoot 'skins.ps1'); Show-Desk }
}
$ui.size.ItemsSource = @('75 %', '100 %', '125 %', '150 %')
$ui.size.Add_SelectionChanged({ param($s, $e) $e.Handled = $true; Try-Do {
    if ($script:settingSize -or -not $script:picked -or $ui.size.SelectedIndex -lt 0) { return }
    $skin = $script:picked.Tag.skin; $from = Get-SkinScale $skin; $to = $widgetSizes[$ui.size.SelectedIndex]
    if ($from -eq $to) { return }
    # A bigger widget at an edge is pushed inwards, so the spot is remembered with the size.
    $at = [int][Windows.Controls.Canvas]::GetLeft($script:picked), [int][Windows.Controls.Canvas]::GetTop($script:picked)
    $script:undo.Push(@{ size = $true; skin = $skin; from = $from; to = $to; at = $at }); $script:redo.Clear(); Show-History
    Set-WidgetSize $skin $to
} })
function Show-Desk {
    if (-not $ui.target.ItemsSource) { $ui.target.ItemsSource = @(Get-Apps) }
    $ui.desk.Children.Clear(); $script:picked = $null; $ui.size.IsEnabled = $false
    $paper = Get-Wallpaper
    if ($paper) { $ui.desk.Background = $paper }
    # Where the bar and dock are, so widgets are not dropped under them.
    foreach ($strip in @((8, 3, ($screen[0] - 16), 30), ((($screen[0] - 320) / 2), ($screen[1] - 60), 320, 52))) {
        $r = New-Object Windows.Shapes.Rectangle -Property @{ Width = $strip[2]; Height = $strip[3]; RadiusX = 10; RadiusY = 10; Fill = $res['Side']; Stroke = $res['Line'] }
        [Windows.Controls.Canvas]::SetLeft($r, $strip[0]); [Windows.Controls.Canvas]::SetTop($r, $strip[1])
        $null = $ui.desk.Children.Add($r)
    }
    $defaults = @{ Clock = 46; System = 136; Volume = 294 }
    foreach ($n in $builtin.Keys) {
        $at = Get-SkinPosition "NexusOS\$n"
        if (-not $at) { $at = ($screen[0] - 184), $defaults[$n] }
        Add-Tile $n "NexusOS\$n" $null $builtin[$n][0] $builtin[$n][1] $at[0] $at[1] $n
    }
    $i = 0
    foreach ($f in Get-ChildItem $store -Filter *.json -ErrorAction SilentlyContinue) {
        $skin = "NexusOS\$(Get-NexusSkinName $f.BaseName)"
        $at = Get-SkinPosition $skin
        if (-not $at) { $at = (16 + ($i % 5) * 188), (48 + [Math]::Floor($i / 5) * 84) }
        $type = (Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).type
        Add-Tile $f.BaseName $skin $f.BaseName 176 72 $at[0] $at[1] $type
        $i++
    }
    $script:guides = @(
        (New-Object Windows.Shapes.Line -Property @{ Y2 = $screen[1]; Stroke = $res['Accent']; StrokeThickness = 3; Visibility = 'Collapsed' }),
        (New-Object Windows.Shapes.Line -Property @{ X2 = $screen[0]; Stroke = $res['Accent']; StrokeThickness = 3; Visibility = 'Collapsed' }))
    foreach ($g in $script:guides) { $null = $ui.desk.Children.Add($g) }
}
# Creates and shows a widget; $at is where it was dropped, if it was.
function Add-Widget($w, $at) {
    Test-WidgetFree $w.name
    Save-NexusWidget $w
    $skin = "NexusOS\$(Get-NexusSkinName $w.name)"
    if (Running Rainmeter) {
        Update-Skins {
            param($new)
            Show-Widget $new.name
            Later 300 {
                param($new)
                if ($new.at) { Set-SkinPosition $new.skin $new.at[0] $new.at[1] }
                Later 150 { Show-Desk }
            } $new
        } @{ name = $w.name; skin = $skin; at = $at }
    } else {
        if ($at) { Set-SkinPosition $skin $at[0] $at[1] }
        Show-Desk
    }
}
function New-Widget($type, $at) {
    $name = $ui.name.Text.Trim()
    if (-not $name) {
        $base = $type.Substring(0, 1).ToUpper() + $type.Substring(1)
        $name = $base; $n = 2
        while (Test-Path (Join-Path $store "$name.json")) { $name = "$base $n"; $n++ }
    }
    $w = [pscustomobject]@{ name = $name; type = $type; text = $ui.body.Text; format = $ui.format.SelectedItem; target = $ui.target.SelectedValue }
    if ($type -eq 'shortcut' -and -not $w.target) { throw 'Pick the shortcut app first.' }
    Add-Widget (Test-NexusWidget $w @(Get-Apps | ForEach-Object id)) $at
    $ui.name.Text = ''
}
foreach ($type in $types) {
    $chip = New-Object Windows.Controls.Button -Property @{ Content = "+  $type"; Tag = $type; Margin = '0,0,0,5'; Cursor = 'Hand' }
    [Windows.Automation.AutomationProperties]::SetName($chip, "add $type")
    # A click adds it in the next free spot; dragging it onto the desktop chooses the spot.
    $chip.Add_PreviewMouseLeftButtonDown({ param($s, $e) $script:from = $e.GetPosition($null) })
    $chip.Add_PreviewMouseMove({ param($s, $e)
        if ($e.LeftButton -ne 'Pressed' -or -not $script:from) { return }
        $now = $e.GetPosition($null)
        if ([Math]::Abs($now.X - $script:from.X) + [Math]::Abs($now.Y - $script:from.Y) -lt 8) { return }
        # The button holds the mouse, which would swallow the drag (and it must not count as a click).
        $script:from = $null; $s.ReleaseMouseCapture()
        $null = [Windows.DragDrop]::DoDragDrop($s, [string]$s.Tag, 'Copy')
    })
    $chip.Add_Click({ param($s) Try-Do { New-Widget ([string]$s.Tag) } })
    $null = $ui.palette.Children.Add($chip)
}
$ui.desk.Add_Drop({ param($s, $e) Try-Do {
    $type = [string]$e.Data.GetData([string])
    if ($types -notcontains $type) { return }
    $p = $e.GetPosition($ui.desk)
    New-Widget $type @([int][Math]::Max(0, [Math]::Min($screen[0] - 176, $p.X - 88)), [int][Math]::Max(0, [Math]::Min($screen[1] - 72, $p.Y - 36)))
} })
$ui.remove.Add_Click({ Try-Do {
    if (-not $script:picked) { throw 'Click a widget on the desktop first.' }
    $name = $script:picked.Tag.name
    if (-not $name) { throw 'Built-in widgets are hidden from their right-click menu on the desktop.' }
    if (Running Rainmeter) { Start-Process $rm -ArgumentList "[!DeactivateConfig $($script:picked.Tag.skin)]"; Start-Sleep -Milliseconds 500 }
    Remove-NexusWidget $name; Show-Desk
} })
$ui.importWidget.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = 'NexusOS widget|*.json' }
    if ($d.ShowDialog()) { Add-Widget (Test-NexusWidget (Read-Limited $d.FileName) @(Get-Apps | ForEach-Object id)) }
} })
