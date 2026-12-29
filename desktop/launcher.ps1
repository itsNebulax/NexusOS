# Alt+D search box. Balanced mode dot-sources it with -Resident so it opens at once; other modes run it on demand.
param([switch]$Resident)
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
[Windows.Media.RenderOptions]::ProcessRenderMode = 'SoftwareOnly'
if (-not $Resident) {
    $first = $false
    $mutex = New-Object Threading.Mutex($true, 'NexusOS.Launcher', [ref]$first)
    if (-not $first) { return }
}
$data = Join-Path $PSScriptRoot 'zebar\nexus\data'
$images = @{}
# The app list is rebuilt in the background, so it is re-read when it changes and may not exist yet.
$index = [pscustomobject]@{ apps = @(); icons = $null; files = @() }
$indexTime = $null
function Read-Index {
    $path = Join-Path $data 'apps.json'
    if (-not (Test-Path $path)) { return }
    $time = (Get-Item $path).LastWriteTimeUtc
    if ($time -eq $script:indexTime) { return }
    try { $script:index = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json; $script:indexTime = $time } catch { }
}
Read-Index
# Timing only, never what you type. Started fresh each session.
$log = Join-Path $PSScriptRoot 'launcher.log'
function Write-Trace($text) { if ($Resident) { Add-Content $log ('{0:HH:mm:ss.fff} {1}' -f (Get-Date), $text) } }
# The one before is kept, so what happened before a restart or crash can still be read.
if ($Resident -and (Test-Path $log)) { Move-Item -LiteralPath $log (Join-Path $PSScriptRoot 'launcher.prev.log') -Force }
if ($Resident) { Set-Content $log ('{0:HH:mm:ss.fff} loading' -f (Get-Date)) }
$hubPath = Join-Path $PSScriptRoot 'hub.ps1'
$theme = Get-Content (Join-Path $PSScriptRoot '..\rainmeter\Skins\NexusOS\@Resources\theme.inc') -ErrorAction SilentlyContinue
$rgb = [regex]::Match(($theme -join "`n"), '(?m)^Accent=(\d+),(\d+),(\d+)')
$accent = if ($rgb.Success) { '#{0:X2}{1:X2}{2:X2}' -f [int]$rgb.Groups[1].Value, [int]$rgb.Groups[2].Value, [int]$rgb.Groups[3].Value } else { '#A78BFA' }

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="NexusOS Launcher" Width="640" Height="468" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
    WindowStartupLocation="CenterScreen" Topmost="True" ShowInTaskbar="False" FontFamily="Segoe UI" Foreground="#ECEAF4" UseLayoutRounding="True">
  <Window.Resources>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="7"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="3" Margin="2,0" Background="#3A3550"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Border Name="panel" CornerRadius="16" Background="#F5110F19" BorderBrush="#3A3550" BorderThickness="1">
    <DockPanel>
      <Border DockPanel.Dock="Top" Margin="12,12,12,6" CornerRadius="22" Background="#14FFFFFF" BorderBrush="$accent" BorderThickness="1" Height="44">
        <Grid>
          <TextBlock Text="&#xE721;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="$accent" VerticalAlignment="Center" Margin="16,0,0,0"/>
          <TextBlock Name="hint" Text="Search apps and files" Foreground="#77738C" FontSize="15" VerticalAlignment="Center" Margin="44,0,0,0"/>
          <TextBox Name="q" FontSize="15" Margin="42,0,14,0" VerticalContentAlignment="Center" Background="Transparent" BorderThickness="0" Foreground="#ECEAF4" CaretBrush="$accent"/>
        </Grid>
      </Border>
      <Border DockPanel.Dock="Bottom" BorderBrush="#26233A" BorderThickness="0,1,0,0" Padding="16,8">
        <TextBlock Foreground="#77738C" FontSize="11" Text="Enter  open        Up / Down  move        Esc  close"/>
      </Border>
      <ListBox Name="list" Margin="8,0" Background="Transparent" BorderThickness="0" Foreground="#ECEAF4" ScrollViewer.HorizontalScrollBarVisibility="Disabled">
        <ListBox.ItemContainerStyle>
          <Style TargetType="ListBoxItem">
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem">
              <Border x:Name="b" CornerRadius="10" Padding="10,6" Background="Transparent"><ContentPresenter/></Border>
              <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#14FFFFFF"/></Trigger>
                <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#26FFFFFF"/></Trigger>
                <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Padding" Value="10,8,10,3"/></Trigger>
              </ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
          </Style>
        </ListBox.ItemContainerStyle>
      </ListBox>
    </DockPanel>
  </Border>
</Window>
"@
$window = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
$q = $window.FindName('q'); $list = $window.FindName('list'); $hint = $window.FindName('hint'); $panel = $window.FindName('panel')
. (Join-Path $PSScriptRoot 'search.ps1')
$dim = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(119, 115, 140))

# A section title; it cannot be selected.
function Header($text) {
    $label = New-Object Windows.Controls.TextBlock -Property @{ Text = $text; FontSize = 11; Foreground = $dim }
    New-Object Windows.Controls.ListBoxItem -Property @{ Content = $label; IsEnabled = $false; Focusable = $false }
}
function Row($name, $icon, $kind, $target, $note) {
    $line = New-Object Windows.Controls.DockPanel
    $right = New-Object Windows.Controls.TextBlock -Property @{ Text = $note; Foreground = $dim; FontSize = 11; VerticalAlignment = 'Center'; MaxWidth = 200; TextTrimming = 'CharacterEllipsis' }
    [Windows.Controls.DockPanel]::SetDock($right, 'Right'); $null = $line.Children.Add($right)
    if ($icon) {
        $path = Join-Path (Split-Path $data) ($icon -replace '/', '\')
        if (-not $images.ContainsKey($path) -and (Test-Path -LiteralPath $path)) {
            # Read the whole picture now, so the file is not held open while the icon scan rewrites it.
            $picture = New-Object Windows.Media.Imaging.BitmapImage
            $picture.BeginInit(); $picture.CacheOption = 'OnLoad'; $picture.DecodePixelWidth = 32; $picture.UriSource = New-Object Uri $path; $picture.EndInit()
            $images[$path] = $picture
        }
        $mark = New-Object Windows.Controls.Image -Property @{ Width = 22; Height = 22; Source = $images[$path] }
    } else {
        $glyph = [char]$(if ($kind -eq 'file') { 0xE8A5 } elseif ($kind -eq 'hub') { 0xE713 } else { 0xE71D })
        $mark = New-Object Windows.Controls.TextBlock -Property @{ Text = [string]$glyph; FontFamily = 'Segoe Fluent Icons, Segoe MDL2 Assets'; FontSize = 17; Width = 22; TextAlignment = 'Center'; VerticalAlignment = 'Center' }
    }
    $mark.Margin = '0,0,12,0'; [Windows.Controls.DockPanel]::SetDock($mark, 'Left'); $null = $line.Children.Add($mark)
    $null = $line.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $name; VerticalAlignment = 'Center'; TextTrimming = 'CharacterEllipsis' }))
    $item = New-Object Windows.Controls.ListBoxItem -Property @{ Content = $line; Tag = @($kind, $target); ToolTip = $(if ($kind -eq 'file') { $target }); HorizontalContentAlignment = 'Stretch' }
    [Windows.Automation.AutomationProperties]::SetName($item, $name)
    $item
}
$tilings = @(@('Layout: columns', 'columns'), @('Layout: rows', 'rows'), @('Layout: main and stack', 'main'), @('Layout: grid', 'grid'))
$places = @(@('Sound settings', 'ms-settings:sound'), @('Display settings', 'ms-settings:display'), @('Network and Wi-Fi settings', 'ms-settings:network-status'), @('Bluetooth devices', 'ms-settings:bluetooth'),
    @('Notification center', 'ms-actioncenter:'), @('Clipboard history settings', 'ms-settings:clipboard'), @('Wallpaper settings', 'ms-settings:personalization-background'), @('Power and battery', 'ms-settings:powersleep'))
function Search {
    $list.Items.Clear()
    $text = $q.Text
    $hint.Visibility = if ($text) { 'Collapsed' } else { 'Visible' }
    $apps = @($index.apps | Where-Object { $_.name.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0 } | Select-Object -First 20)
    if ($apps) { $null = $list.Items.Add((Header 'Applications')) }
    foreach ($a in $apps) { $null = $list.Items.Add((Row $a.name $a.icon 'app' $a.id 'Application')) }
    if ('NexusOS Hub settings themes widgets'.IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
        $null = $list.Items.Add((Header 'NexusOS'))
        $null = $list.Items.Add((Row 'NexusOS Hub' $null 'hub' '' 'Settings'))
        if ($Resident) { $null = $list.Items.Add((Row 'Quick settings' $null 'quick' '' 'Volume, brightness')) }
    }
    if ($Resident -and $text) {
        $layouts = @($tilings | Where-Object { $_[0].IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
        if ($layouts) { $null = $list.Items.Add((Header 'Tiling')) }
        foreach ($l in $layouts) { $null = $list.Items.Add((Row $l[0] $null 'layout' $l[1] 'This workspace')) }
    }
    # Typing "clip" lists what was copied; nothing is shown otherwise.
    if ($Resident -and $text -like 'clip*') { Remove-OldClips }
    if ($Resident -and $text -like 'clip*' -and $clips -and $clips.Count) {
        $null = $list.Items.Add((Header 'Clipboard'))
        foreach ($c in $clips.text) { $line = ($c -replace '\s+', ' ').Trim(); if ($line.Length -gt 60) { $line = $line.Substring(0, 60) + '...' }; $null = $list.Items.Add((Row $line $null 'clip' $c 'Copy')) }
        # Last, so Enter right after typing "clip" copies instead of wiping.
        $null = $list.Items.Add((Row 'Clear clipboard history' $null 'clip-clear' '' 'Forget all'))
    }
    # Windows' own screens. Clipboard history and notifications stay with Windows, which keeps them on this PC.
    $windows = @($places | Where-Object { $text -and $_[0].IndexOf($text, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    if ($windows) { $null = $list.Items.Add((Header 'Windows')) }
    foreach ($w in $windows) { $null = $list.Items.Add((Row $w[0] $null 'app-uri' $w[1] 'Settings')) }
    if (-not $list.Items.Count) { $empty = Header 'Nothing found yet'; $empty.Tag = @('none'); $null = $list.Items.Add($empty) }
    if ((Get-SearchTerm $text).Length -ge 2) { Start-FileSearch }
    # The first real result, not the section title.
    $list.SelectedIndex = -1
    for ($i = 0; $i -lt $list.Items.Count; $i++) { if ($list.Items[$i].IsEnabled) { $list.SelectedIndex = $i; break } }
    if ($list.Items.Count) { $list.ScrollIntoView($list.Items[0]) }
}
# Fades and settles in. The window is already up and typable while this runs.
function Start-Fade {
    if ($script:saver -or -not [Windows.SystemParameters]::ClientAreaAnimation) { return }
    $time = New-Object Windows.Duration ([TimeSpan]::FromMilliseconds(110))
    $move = New-Object Windows.Media.TranslateTransform
    $panel.RenderTransform = $move
    $panel.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-Object Windows.Media.Animation.DoubleAnimation(0.2, 1, $time)))
    $move.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-Object Windows.Media.Animation.DoubleAnimation(10, 0, $time)))
}
function Open-Selected {
    $item = $list.SelectedItem
    if (-not $item) { return }
    $kind, $target = $item.Tag
    # A file is only shown in Explorer, never run.
    if ($kind -eq 'hub' -and $Resident) { Open-Hub }
    elseif ($kind -eq 'hub') { Start-Process conhost.exe -ArgumentList '--headless', 'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-STA', '-File', ('"' + $hubPath + '"') }
    elseif ($kind -eq 'clip') { Copy-Clip $target }
    elseif ($kind -eq 'clip-clear') { Clear-Clips }
    elseif ($kind -eq 'quick') {
        Hide-Launcher
        $later = New-Object Windows.Threading.DispatcherTimer
        $later.Interval = [TimeSpan]::FromMilliseconds(150)
        $later.Add_Tick({ param($s) $s.Stop(); Show-QuickPanel })
        $later.Start()
        return
    }
    elseif ($kind -eq 'layout') {
        # The launcher has to be gone first, so the windows have the keyboard again.
        Hide-Launcher
        $later = New-Object Windows.Threading.DispatcherTimer
        $later.Interval = [TimeSpan]::FromMilliseconds(150); $later.Tag = $target
        $later.Add_Tick({ param($s) $s.Stop(); Set-Tiling $s.Tag })
        $later.Start()
        return
    }
    elseif ($kind -eq 'app-uri') { Start-Process "$env:windir\explorer.exe" $target }
    elseif ($kind -eq 'app') { Start-Process "$env:windir\explorer.exe" "shell:AppsFolder\$target" } else { Start-Process "$env:windir\explorer.exe" "/select,`"$target`"" }
    Hide-Launcher
}
function Hide-Launcher { if ($Resident) { $window.Hide() } else { $window.Close() } }
function Show-Launcher {
    # Toggle only when it has the keyboard; a launcher stuck behind another window is brought forward.
    if ($window.IsVisible -and $window.IsActive) { Write-Trace 'closed by key'; $window.Hide(); return }
    Read-Index
    $q.Text = ''; Search
    # On the screen being worked on, which also covers a changed resolution.
    if ($Resident) { $area = (Get-ActiveScreen).WorkingArea; $unit = Get-UnitScale; $window.Left = $area.X * $unit + ($area.Width * $unit - $window.Width) / 2; $window.Top = $area.Y * $unit + ($area.Height * $unit - $window.Height) / 2 }
    $window.Show(); $null = $window.Activate(); $null = $q.Focus()
    Start-Fade
    Write-Trace "shown active=$($window.IsActive)"
}
$script:closing = $false
$window.Add_Closing({ $script:closing = $true })
$window.Add_Deactivated({ if (-not $script:closing) { Write-Trace 'lost focus'; Hide-Launcher } })
$q.Add_TextChanged({ Search })
$window.Add_PreviewKeyDown({ param($s, $e)
    if ($e.Key -eq 'Escape') { Hide-Launcher; $e.Handled = $true }
    elseif ($e.Key -eq 'Return') { Open-Selected }
    elseif ($e.Key -eq 'Down' -or $e.Key -eq 'Up') {
        $step = if ($e.Key -eq 'Down') { 1 } else { -1 }
        # Section titles are stepped over.
        $next = $list.SelectedIndex + $step
        while ($next -ge 0 -and $next -lt $list.Items.Count -and -not $list.Items[$next].IsEnabled) { $next += $step }
        if ($next -ge 0 -and $next -lt $list.Items.Count) { $list.SelectedIndex = $next }
        $list.ScrollIntoView($list.SelectedItem); $e.Handled = $true
    }
})
$list.Add_MouseLeftButtonUp({ Open-Selected })
if ($Resident) {
    # Draw once far off screen, so the first real opening is already warm.
    Search
    $window.WindowStartupLocation = 'Manual'; $window.Left = -5000; $window.Opacity = 0
    $window.Show(); $window.Hide()
    $window.Left = ([Windows.SystemParameters]::PrimaryScreenWidth - $window.Width) / 2; $window.Top = ([Windows.SystemParameters]::PrimaryScreenHeight - $window.Height) / 2; $window.Opacity = 1
    return
}
$window.Add_ContentRendered({ $window.Activate(); $null = $q.Focus() })
Search
$null = $window.ShowDialog()
