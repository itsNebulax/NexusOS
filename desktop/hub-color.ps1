# The accent picker: a saturation/brightness square, a hue strip, a HEX box and a live preview. Dot-sourced by hub.ps1.
function ConvertTo-Rgb([double]$h, [double]$s, [double]$v) {
    $i = [int][Math]::Floor($h / 60.0) % 6; $f = $h / 60.0 - [Math]::Floor($h / 60.0)
    $p = $v * (1 - $s); $q = $v * (1 - $f * $s); $t = $v * (1 - (1 - $f) * $s)
    $c = @(@($v, $t, $p), @($q, $v, $p), @($p, $v, $t), @($p, $q, $v), @($t, $p, $v), @($v, $p, $q))[$i]
    ($c | ForEach-Object { [int][Math]::Round($_ * 255.0) }) -join ','
}
function ConvertTo-Hsv($rgb) {
    $r, $g, $b = $rgb -split ',' | ForEach-Object { [double]$_ / 255.0 }
    $max = [Math]::Max($r, [Math]::Max($g, $b)); $min = [Math]::Min($r, [Math]::Min($g, $b)); $d = $max - $min
    $h = if ($d -eq 0) { 0 } elseif ($max -eq $r) { 60 * (($g - $b) / $d % 6) } elseif ($max -eq $g) { 60 * (($b - $r) / $d + 2) } else { 60 * (($r - $g) / $d + 4) }
    if ($h -lt 0) { $h += 360 }
    [double]$h, [double]$(if ($max -eq 0) { 0 } else { $d / $max }), [double]$max
}
$script:hsv = 250.0, 0.44, 0.98
$script:accent = '167,139,250'
# Draws everything from the current hue, saturation and brightness.
function Show-Color([switch]$FromHex) {
    $h, $s, $v = $script:hsv
    $script:accent = ConvertTo-Rgb $h $s $v
    $ui.svHue.Fill = Brush (ConvertTo-Rgb $h 1 1)
    [Windows.Controls.Canvas]::SetLeft($ui.svDot, $s * $ui.sv.Width - 7); [Windows.Controls.Canvas]::SetTop($ui.svDot, (1 - $v) * $ui.sv.Height - 7)
    [Windows.Controls.Canvas]::SetLeft($ui.hueDot, $h / 360.0 * $ui.hue.Width - 4)
    $ui.swatch.Background = Brush $script:accent
    if (-not $FromHex) { $script:settingHex = $true; $ui.hex.Text = '#' + -join (($script:accent -split ',') | ForEach-Object { '{0:X2}' -f [int]$_ }); $script:settingHex = $false }
    $t = Get-Theme
    $t.accent = $script:accent; $t.opacity = [int]$ui.opacity.Value; $t.gap = [int]$ui.gap.Value
    $ui.live.Child = New-Preview $t
}
function Read-Point($element, $e) {
    $p = $e.GetPosition($element)
    [Math]::Max(0.0, [Math]::Min(1.0, [double]($p.X / $element.Width))), [Math]::Max(0.0, [Math]::Min(1.0, [double]($p.Y / $element.Height)))
}
function Connect-Drag($element, [scriptblock]$use) {
    $element.Tag = $use
    $element.Add_MouseLeftButtonDown({ param($s, $e) $null = $s.CaptureMouse(); & $s.Tag $s $e })
    $element.Add_MouseMove({ param($s, $e) if ($s.IsMouseCaptured) { & $s.Tag $s $e } })
    $element.Add_MouseLeftButtonUp({ param($s, $e) $s.ReleaseMouseCapture() })
}
Connect-Drag $ui.sv { param($s, $e) $x, $y = Read-Point $s $e; $script:hsv = $script:hsv[0], $x, (1.0 - $y); Show-Color }
Connect-Drag $ui.hue { param($s, $e) $x, $y = Read-Point $s $e; $script:hsv = [Math]::Min(359.9, $x * 360.0), $script:hsv[1], $script:hsv[2]; Show-Color }
$ui.hex.Add_TextChanged({
    if ($script:settingHex -or $ui.hex.Text -notmatch '^#?([0-9a-fA-F]{6})$') { return }
    $n = $matches[1]
    $rgb = (0, 2, 4 | ForEach-Object { [Convert]::ToInt32($n.Substring($_, 2), 16) }) -join ','
    $script:hsv = ConvertTo-Hsv $rgb
    Show-Color -FromHex
})
$ui.opacity.Add_ValueChanged({ Show-Color })
$ui.gap.Add_ValueChanged({ Show-Color })
