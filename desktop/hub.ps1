# Nexus Hub: appearance, themes, widgets, plugins, shortcuts, performance. Runs only while open.
Add-Type -AssemblyName PresentationFramework
# No GPU buffers for a small settings window: about 13 MB less.
[Windows.Media.RenderOptions]::ProcessRenderMode = 'SoftwareOnly'
$first = $false
$mutex = New-Object Threading.Mutex($true, 'NexusOS.Hub', [ref]$first)
if (-not $first) { return }
. (Join-Path $PSScriptRoot 'core.ps1')
. (Join-Path $PSScriptRoot 'backup.ps1')
$rm = Join-Path $root 'rainmeter\Rainmeter.exe'
$rmIni = Join-Path $root 'rainmeter\Rainmeter.ini'
$recordFlag = Join-Path $PSScriptRoot 'recording.flag'
$glyph = 'Segoe Fluent Icons, Segoe MDL2 Assets'

# The app list is only read when something needs it; a fresh install may not have it yet.
function Get-Apps {
    if ($null -eq $script:apps) {
        $path = Join-Path $PSScriptRoot 'zebar\nexus\data\apps.json'
        $script:apps = @(if (Test-Path $path) { (Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json).apps })
    }
    $script:apps
}
function Running($name) { [bool](Get-Process $name -ErrorAction SilentlyContinue) }

# ---- theme: the same checked fields are used by the sliders and by imported files
# Runs something a little later without freezing the window. No closures: they cannot see this script's
# functions, so whatever the action needs is passed in.
function Later($ms, [scriptblock]$action, $with) {
    $timer = New-Object Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds($ms)
    $timer.Tag = @{ action = $action; with = $with }
    $timer.Add_Tick({ param($s) $s.Stop(); $job = $s.Tag; Try-Do { & $job.action $job.with } })
    $timer.Start()
}
function Update-Skins($then, $with) {
    if (-not (Running Rainmeter)) { return }
    Start-Process $rm '!RefreshApp'
    Later 600 {
        param($job)
        Set-Content (Join-Path $PSScriptRoot 'refresh.flag') '1'
        if ($job.then) { & $job.then $job.with }
    } @{ then = $then; with = $with }
}
function Set-Theme($t) {
    $t = Set-ThemeFiles $t
    Set-Accent $t.accent
    Update-Skins
}

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="Nexus Hub" Width="920" Height="620" MinWidth="760" MinHeight="520" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" UseLayoutRounding="True">
  <WindowChrome.WindowChrome><WindowChrome CaptionHeight="40" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/></WindowChrome.WindowChrome>
  <Grid>
    <TabControl Name="tabs" BorderThickness="0">
      <TabItem Header="Appearance" Tag="&#xE790;"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="0,0,12,0">
        <TextBlock Text="Appearance" Tag="h1"/><TextBlock Text="Accent, panels and window spacing." Tag="sub"/>
        <WrapPanel Name="presets"/>
        <TextBlock Text="Accent color" Tag="label"/>
        <StackPanel Orientation="Horizontal">
          <StackPanel>
            <Canvas Name="sv" Width="240" Height="130" ClipToBounds="True" Cursor="Cross">
              <Rectangle Name="svHue" Width="240" Height="130" RadiusX="8" RadiusY="8"/>
              <Rectangle Width="240" Height="130" RadiusX="8" RadiusY="8"><Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#FFFFFFFF" Offset="0"/><GradientStop Color="#00FFFFFF" Offset="1"/></LinearGradientBrush></Rectangle.Fill></Rectangle>
              <Rectangle Width="240" Height="130" RadiusX="8" RadiusY="8"><Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#00000000" Offset="0"/><GradientStop Color="#FF000000" Offset="1"/></LinearGradientBrush></Rectangle.Fill></Rectangle>
              <Ellipse Name="svDot" Width="14" Height="14" Stroke="White" StrokeThickness="2"/>
            </Canvas>
            <Canvas Name="hue" Width="240" Height="14" Margin="0,8,0,0" Cursor="Hand">
              <Rectangle Width="240" Height="14" RadiusX="7" RadiusY="7"><Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#FF0000" Offset="0"/><GradientStop Color="#FFFF00" Offset="0.167"/><GradientStop Color="#00FF00" Offset="0.333"/><GradientStop Color="#00FFFF" Offset="0.5"/><GradientStop Color="#0000FF" Offset="0.667"/><GradientStop Color="#FF00FF" Offset="0.833"/><GradientStop Color="#FF0000" Offset="1"/></LinearGradientBrush></Rectangle.Fill></Rectangle>
              <Rectangle Name="hueDot" Width="8" Height="18" Canvas.Top="-2" RadiusX="3" RadiusY="3" Stroke="White" StrokeThickness="2"/>
            </Canvas>
            <StackPanel Orientation="Horizontal" Margin="0,10,0,0"><Border Name="swatch" Width="30" Height="30" CornerRadius="8" Margin="0,0,8,0"/><TextBox Name="hex" Width="100" MaxLength="7"/></StackPanel>
          </StackPanel>
          <Border Name="live" Margin="20,0,0,0" VerticalAlignment="Top"/>
        </StackPanel>
        <TextBlock Text="Panel opacity" Tag="label"/><Slider Name="opacity" Minimum="80" Maximum="255"/>
        <TextBlock Text="Gap between windows" Tag="label"/><Slider Name="gap" Maximum="40" IsSnapToTickEnabled="True" TickFrequency="1"/>
        <TextBlock Text="Font" Tag="label"/><ComboBox Name="font" Width="260" HorizontalAlignment="Left"/>
        <WrapPanel Margin="0,14,0,0"><Button Name="apply" Content="Apply"/><Button Name="export" Content="Export theme"/><Button Name="import" Content="Import theme"/></WrapPanel>
      </StackPanel></ScrollViewer></TabItem>
      <TabItem Header="Themes" Tag="&#xE771;"><DockPanel>
        <StackPanel DockPanel.Dock="Top"><TextBlock Text="Themes" Tag="h1"/><TextBlock Text="Pick a card, then apply it." Tag="sub"/></StackPanel>
        <WrapPanel DockPanel.Dock="Bottom"><Button Name="useTheme" Content="Apply theme"/><Button Name="addTheme" Content="Add theme file"/><Button Name="dropTheme" Content="Delete"/></WrapPanel>
        <ListBox Name="gallery"><ListBox.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListBox.ItemsPanel></ListBox>
      </DockPanel></TabItem>
      <TabItem Header="Widgets" Tag="&#xE80A;"><DockPanel>
        <StackPanel DockPanel.Dock="Top"><TextBlock Text="Widgets" Tag="h1"/><TextBlock Text="Drag to move: edges snap to each other. Drag a type from the left to add one." Tag="sub"/></StackPanel>
        <WrapPanel DockPanel.Dock="Bottom"><Button Name="undo" Content="Undo" ToolTip="Ctrl+Z" IsEnabled="False"/><Button Name="redo" Content="Redo" ToolTip="Ctrl+Y" IsEnabled="False"/><Button Name="remove" Content="Delete selected"/><ComboBox Name="size" Width="90" Margin="0,4,8,0" ToolTip="Size of the selected widget" IsEnabled="False"/><Button Name="importWidget" Content="Import widget"/></WrapPanel>
        <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="150"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="0,0,12,0">
            <StackPanel Name="palette"/>
            <TextBlock Text="Name (optional)" Tag="label"/><TextBox Name="name" MaxLength="24"/>
            <TextBlock Text="Text" Tag="label"/><TextBox Name="body" MaxLength="120" Text="Hello"/>
            <TextBlock Text="Clock format" Tag="label"/><ComboBox Name="format"/>
            <TextBlock Text="Shortcut app" Tag="label"/><ComboBox Name="target" DisplayMemberPath="name" SelectedValuePath="id"/>
          </StackPanel></ScrollViewer>
          <Viewbox Grid.Column="1" VerticalAlignment="Top">
            <Border BorderBrush="#282636" BorderThickness="3" CornerRadius="14" Background="#09080F"><Canvas Name="desk" AllowDrop="True" ClipToBounds="True" Background="Transparent"/></Border>
          </Viewbox>
        </Grid>
      </DockPanel></TabItem>
      <TabItem Header="Plugins" Tag="&#xEA86;"><DockPanel>
        <StackPanel DockPanel.Dock="Top"><TextBlock Text="Plugins" Tag="h1"/><TextBlock Text="A plugin is a data file with widgets and a theme. It cannot run programs." Tag="sub"/></StackPanel>
        <WrapPanel DockPanel.Dock="Bottom"><Button Name="addPlugin" Content="Install plugin"/><Button Name="togglePlugin" Content="Enable / disable"/><Button Name="dropPlugin" Content="Remove"/></WrapPanel>
        <ListBox Name="plugins"/>
      </DockPanel></TabItem>
      <TabItem Header="Shortcuts" Tag="&#xE765;"><DockPanel>
        <StackPanel DockPanel.Dock="Top"><TextBlock Text="Shortcuts" Tag="h1"/><TextBlock Text="Click a shortcut and press the new keys. Ctrl+Alt+Shift+Q stays reserved for emergency exit." Tag="sub"/></StackPanel>
        <WrapPanel DockPanel.Dock="Bottom"><Button Name="saveKeys" Content="Save shortcuts"/><Button Name="cancelKey" Content="Cancel recording" IsEnabled="False"/></WrapPanel>
        <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Name="keys" Margin="0,0,12,0"/></ScrollViewer>
      </DockPanel></TabItem>
      <TabItem Name="perfTab" Header="Performance" Tag="&#xE9D9;"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="0,0,12,0">
        <TextBlock Text="Performance" Tag="h1"/><TextBlock Name="total" Text="Reading..." Tag="sub"/>
        <UniformGrid Name="graphs" Columns="2"/>
        <TextBlock Name="perf" FontFamily="Consolas" Margin="0,8,0,0"/>
      </StackPanel></ScrollViewer></TabItem>
      <TabItem Header="Desktop" Tag="&#xE80F;"><DockPanel>
        <StackPanel DockPanel.Dock="Top"><TextBlock Text="Desktop" Tag="h1"/><TextBlock Text="Workspaces, dock pins, automatic theme and clipboard history." Tag="sub"/></StackPanel>
        <WrapPanel DockPanel.Dock="Bottom"><Button Name="saveDesktop" Content="Save"/></WrapPanel>
        <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="0,0,12,0">
          <TextBlock Text="Workspaces: name, icon, wallpaper" Tag="label"/><StackPanel Name="spaces"/>
          <TextBlock Text="Dock pins" Tag="label"/>
          <ListBox Name="pinList" MaxHeight="190"/>
          <WrapPanel><Button Name="pinUp" Content="Move up"/><Button Name="pinDown" Content="Move down"/><Button Name="pinRemove" Content="Unpin"/></WrapPanel>
          <WrapPanel Margin="0,6,0,0"><ComboBox Name="pinApp" Width="260" DisplayMemberPath="name" Margin="0,4,8,0"/><Button Name="pinAdd" Content="Pin app"/></WrapPanel>
          <TextBlock Text="Tiling" Tag="label"/>
          <CheckBox Name="autoTile" Content="New windows split the longer side" Foreground="#ECEAF4"/>
          <TextBlock Text="Automatic theme" Tag="label"/>
          <CheckBox Name="autoOn" Content="Follow the Windows light or dark setting" Foreground="#ECEAF4" Margin="0,0,0,6"/>
          <WrapPanel><TextBlock Text="Light" VerticalAlignment="Center" Margin="0,0,6,0"/><ComboBox Name="lightTheme" Width="150" Margin="0,0,16,0"/><TextBlock Text="Dark" VerticalAlignment="Center" Margin="0,0,6,0"/><ComboBox Name="darkTheme" Width="150"/></WrapPanel>
          <TextBlock Text="Clipboard history" Tag="label"/>
          <CheckBox Name="clipOn" Content="Remember copied text (in memory only; type clip in the launcher)" Foreground="#ECEAF4"/>
          <WrapPanel Margin="0,6,0,0"><TextBlock Text="Forget after" VerticalAlignment="Center" Margin="0,4,8,0"/><ComboBox Name="clipTime" Width="130" Margin="0,4,8,0"/><Button Name="clipClear" Content="Clear history now"/></WrapPanel>
          <TextBlock Text="Copies that password managers mark are skipped. An unmarked password would be kept until it expires." Tag="sub"/>
          <TextBlock Text="Backup" Tag="label"/>
          <WrapPanel><Button Name="backupSave" Content="Back up..."/><Button Name="backupLoad" Content="Restore..."/></WrapPanel>
        </StackPanel></ScrollViewer>
      </DockPanel></TabItem>
      <TabItem Header="Notifications" Tag="&#xEA8F;"><DockPanel>
        <StackPanel DockPanel.Dock="Top"><TextBlock Text="Notifications" Tag="h1"/><TextBlock Text="What Windows is holding right now. Read when you open this page." Tag="sub"/></StackPanel>
        <WrapPanel DockPanel.Dock="Bottom"><Button Name="openCenter" Content="Open Windows notification center"/></WrapPanel>
        <ListBox Name="notes"/>
      </DockPanel></TabItem>
      <TabItem Header="Quick settings" Tag="&#xE9E9;"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel Margin="0,0,12,0">
        <TextBlock Text="Quick settings" Tag="h1"/><TextBlock Text="Brightness and network here; everything else opens the matching Windows page." Tag="sub"/>
        <TextBlock Text="Screen brightness" Tag="label"/><Slider Name="bright" Minimum="5" Maximum="100" IsSnapToTickEnabled="True" TickFrequency="5"/>
        <TextBlock Text="Network" Tag="label"/><TextBlock Name="net" TextWrapping="Wrap"/>
        <TextBlock Text="Windows pages" Tag="label"/><WrapPanel Name="pages"/>
      </StackPanel></ScrollViewer></TabItem>
      <TabItem Header="About" Tag="&#xE946;"><StackPanel>
        <TextBlock Name="version" Tag="h1"/><TextBlock Text="A desktop layer on Windows, built on GlazeWM and Rainmeter." Tag="sub"/>
        <TextBlock TextWrapping="Wrap" Text="Widgets and themes are plain data files. Importing one cannot run programs; a shortcut widget can only open an app already installed here. See docs\SDK.md."/>
        <TextBlock TextWrapping="Wrap" Margin="0,10,0,0" Text="Start at sign-in is off until crash recovery is fully verified."/>
      </StackPanel></TabItem>
    </TabControl>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,8,8,0">
      <Button Name="min" Content="&#xE921;" Tag="#201E2C" WindowChrome.IsHitTestVisibleInChrome="True"/>
      <Button Name="close" Content="&#xE8BB;" Tag="#A33B52" WindowChrome.IsHitTestVisibleInChrome="True"/>
    </StackPanel>
    <Border Name="toast" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="20" Padding="14,9" CornerRadius="10" Background="#242133" BorderThickness="1" Visibility="Collapsed" MaxWidth="420">
      <TextBlock Name="toastText" TextWrapping="Wrap"/></Border>
  </Grid>
</Window>
'@
$window = [Windows.Markup.XamlReader]::Parse($xaml)
$window.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui.xaml'))))
$res = $window.Resources.MergedDictionaries[0]
$ui = @{}
'tabs', 'presets', 'sv', 'svHue', 'svDot', 'hue', 'hueDot', 'swatch', 'hex', 'live', 'undo', 'redo', 'bright', 'net', 'pages', 'opacity', 'gap', 'font', 'apply', 'export', 'import', 'gallery', 'useTheme', 'addTheme', 'dropTheme', 'desk', 'palette', 'name', 'body', 'format', 'target', 'remove', 'importWidget',
'plugins', 'addPlugin', 'togglePlugin', 'dropPlugin', 'keys', 'saveKeys', 'cancelKey', 'perfTab', 'total', 'graphs', 'perf', 'min', 'close', 'toast', 'toastText', 'spaces', 'pinList', 'pinUp', 'pinDown', 'pinRemove', 'pinApp', 'pinAdd', 'autoOn', 'lightTheme', 'darkTheme', 'clipOn', 'saveDesktop', 'notes', 'openCenter', 'size', 'clipTime', 'autoTile', 'clipClear', 'backupSave', 'backupLoad', 'version' | ForEach-Object { $ui[$_] = $window.FindName($_) }
$window.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, 'Bg')
$ui.tabs.Style = $res['Nav']
foreach ($item in $ui.tabs.Items) { $item.Style = $res['NavItem'] }
# Headings are marked with Tag in the markup above and styled here, once the dictionary is loaded.
function Set-Styles($element) {
    foreach ($child in [Windows.LogicalTreeHelper]::GetChildren($element)) {
        if ($child -isnot [Windows.DependencyObject]) { continue }
        if ($child -is [Windows.Controls.TextBlock] -and $child.Tag) { $child.Style = $res[@{ h1 = 'H1'; sub = 'Sub'; label = 'Label' }[[string]$child.Tag]] }
        Set-Styles $child
    }
}
Set-Styles $window
$ui.version.Text = "NexusOS $(Get-Content (Join-Path $root 'VERSION'))"; $ui.version.Style = $res['H1']
foreach ($b in $ui.min, $ui.close) { $b.Style = $res['WinButton'] }
$ui.min.Add_Click({ $window.WindowState = 'Minimized' })
$ui.close.Add_Click({ $window.Close() })
# A borderless window maximizes past the screen edges and under the bar, so it stays at its own size.
$window.Add_StateChanged({ if ($window.WindowState -eq 'Maximized') { $window.WindowState = 'Normal' } })
function Brush($rgb, [byte]$alpha = 255) {
    $p = [byte[]]($rgb -split ',')
    New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb($alpha, $p[0], $p[1], $p[2]))
}
# A resource keeps whatever object it is given, so it must not be PowerShell's wrapper.
function Set-Accent($rgb) { $res['Accent'] = (Brush $rgb).PSObject.BaseObject }

$toastTimer = New-Object Windows.Threading.DispatcherTimer
$toastTimer.Interval = [TimeSpan]::FromSeconds(4)
$toastTimer.Add_Tick({ $toastTimer.Stop(); $ui.toast.Visibility = 'Collapsed' })
function Say($text, [switch]$Problem) {
    $ui.toastText.Text = $text
    $ui.toast.BorderBrush = if ($Problem) { Brush '230,90,110' } else { $res['Accent'] }
    $ui.toast.Visibility = 'Visible'
    $toastTimer.Stop(); $toastTimer.Start()
}
function Try-Do($action) { try { & $action } catch { Say $_.Exception.Message -Problem } }

# A short fade and slide when a page opens; skipped when Windows animations are off.
function Animate($element) {
    if (-not [Windows.SystemParameters]::ClientAreaAnimation) { return }
    $time = New-Object Windows.Duration ([TimeSpan]::FromMilliseconds(170))
    $move = New-Object Windows.Media.TranslateTransform
    $element.RenderTransform = $move
    $element.BeginAnimation([Windows.UIElement]::OpacityProperty, (New-Object Windows.Media.Animation.DoubleAnimation(0, 1, $time)))
    $move.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (New-Object Windows.Media.Animation.DoubleAnimation(12, 0, $time)))
}

# ---- appearance
$ui.font.ItemsSource = $fonts
function Show-Theme($t) {
    $ui.opacity.Value = $t.opacity; $ui.gap.Value = $t.gap; $ui.font.SelectedItem = $t.font
    $script:hsv = ConvertTo-Hsv $t.accent; Show-Color
}
function Read-Controls {
    $t = Get-Theme
    $t.accent = $script:accent
    $t.opacity = [int]$ui.opacity.Value; $t.gap = [int]$ui.gap.Value; $t.font = [string]$ui.font.SelectedItem
    $t
}
$presets = [ordered]@{ Violet = '167,139,250'; Ice = '96,200,250'; Rose = '250,120,170'; Mint = '110,245,200' }
foreach ($p in $presets.GetEnumerator()) {
    $row = New-Object Windows.Controls.StackPanel -Property @{ Orientation = 'Horizontal' }
    $null = $row.Children.Add((New-Object Windows.Shapes.Ellipse -Property @{ Width = 12; Height = 12; Margin = '0,0,8,0'; Fill = (Brush $p.Value) }))
    $null = $row.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $p.Key }))
    $button = New-Object Windows.Controls.Button -Property @{ Content = $row; Tag = $p.Value }
    $button.Add_Click({ param($s) Try-Do { $t = Read-Controls; $t.accent = [string]$s.Tag; Show-Theme $t; Set-Theme $t } })
    $null = $ui.presets.Children.Add($button)
}
$ui.apply.Add_Click({ Try-Do { Set-Theme (Read-Controls); Say 'Theme applied.' } })
$ui.export.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.SaveFileDialog -Property @{ Filter = 'NexusOS theme|*.nexustheme'; FileName = 'my-theme.nexustheme' }
    if ($d.ShowDialog()) { ConvertTo-Json (Read-Controls) | Set-Content $d.FileName -Encoding UTF8 }
} })
$ui.import.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = 'NexusOS theme|*.nexustheme' }
    if ($d.ShowDialog()) { $t = Read-Limited $d.FileName; Set-Theme $t; Show-Theme $t }
} })

# ---- theme cards: a small desktop drawn in the theme's own colours
function Box($canvas, $x, $y, $w, $h, $fill, $radius = 3, $stroke) {
    $r = New-Object Windows.Shapes.Rectangle -Property @{ Width = $w; Height = $h; RadiusX = $radius; RadiusY = $radius; Fill = $fill }
    if ($stroke) { $r.Stroke = $stroke; $r.StrokeThickness = 1 }
    [Windows.Controls.Canvas]::SetLeft($r, $x); [Windows.Controls.Canvas]::SetTop($r, $y)
    $null = $canvas.Children.Add($r)
}
# The wallpaper in use, loaded small and once.
function Get-Wallpaper {
    if ($null -eq $script:wallpaper) {
        $script:wallpaper = $false
        $path = [string](Get-ItemProperty 'HKCU:\Control Panel\Desktop' -ErrorAction SilentlyContinue).WallPaper
        if ($path -and (Test-Path -LiteralPath $path)) {
            try {
                $picture = New-Object Windows.Media.Imaging.BitmapImage
                $picture.BeginInit(); $picture.CacheOption = 'OnLoad'; $picture.DecodePixelWidth = 640; $picture.UriSource = New-Object Uri $path; $picture.EndInit()
                $script:wallpaper = New-Object Windows.Media.ImageBrush $picture
                $script:wallpaper.Stretch = 'UniformToFill'
            } catch { }
        }
    }
    $script:wallpaper
}
function New-Preview($t) {
    $c = New-Object Windows.Controls.Canvas -Property @{ Width = 180; Height = 104; ClipToBounds = $true }
    $paper = Get-Wallpaper
    Box $c 0 0 180 104 $(if ($paper) { $paper } else { Brush $t.background }) 8
    Box $c 0 0 180 104 (Brush $t.accent 18) 8
    Box $c 6 5 168 9 (Brush $t.background) 4 (Brush $t.accent 90)
    Box $c 11 8 16 3 (Brush $t.text) 1
    $gap = [Math]::Max(2, [int]($t.gap / 3))
    Box $c 8 (19) 78 64 (Brush $t.background) 5 (Brush $t.accent)
    Box $c (86 + $gap) 19 (86 - $gap) 30 (Brush $t.background) 5 (Brush $t.accent 80)
    Box $c (86 + $gap) (49 + $gap) (86 - $gap) (34 - $gap) (Brush $t.background) 5 (Brush $t.accent 80)
    foreach ($line in 0..2) { Box $c 15 (28 + $line * 9) (50 - $line * 12) 3 (Brush $t.text 140) 1 }
    Box $c 15 62 30 10 (Brush $t.accent) 4
    Box $c 62 89 56 11 (Brush $t.background) 5 (Brush $t.accent 90)
    foreach ($dot in 0..3) { Box $c (69 + $dot * 12) 92 5 5 (Brush $t.accent) 2 }
    $c
}
function Show-Gallery {
    $ui.gallery.Items.Clear()
    $now = (Get-Theme).accent
    foreach ($f in Get-ChildItem $themeStore -Filter *.nexustheme -ErrorAction SilentlyContinue) {
        try { $t = Test-NexusTheme (Read-Limited $f.FullName) } catch { continue }
        $card = New-Object Windows.Controls.StackPanel
        $null = $card.Children.Add((New-Preview $t))
        $label = if ($t.accent -eq $now) { "$($f.BaseName)  (in use)" } else { $f.BaseName }
        $null = $card.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $label; Margin = '2,8,0,0' }))
        $item = New-Object Windows.Controls.ListBoxItem -Property @{ Content = $card; Tag = $f.FullName; Padding = '8'; Margin = '0,0,8,8' }
        [Windows.Automation.AutomationProperties]::SetName($item, $f.BaseName)
        $null = $ui.gallery.Items.Add($item)
    }
}
$ui.useTheme.Add_Click({ Try-Do {
    if (-not $ui.gallery.SelectedItem) { return }
    $t = Read-Limited $ui.gallery.SelectedItem.Tag; Set-Theme $t; Show-Theme $t; Show-Gallery; Say 'Theme applied.'
} })
$ui.addTheme.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = 'NexusOS theme|*.nexustheme' }
    if (-not $d.ShowDialog()) { return }
    $target = Join-Path $themeStore ([IO.Path]::GetFileName($d.FileName))
    if (Test-Path -LiteralPath $target) { throw 'A theme with that file name is already in the gallery.' }
    Save-Json (Test-NexusTheme (Read-Limited $d.FileName)) $target
    Show-Gallery
} })
$ui.dropTheme.Add_Click({ Try-Do { if ($ui.gallery.SelectedItem) { Remove-Item -LiteralPath $ui.gallery.SelectedItem.Tag; Show-Gallery } } })

. (Join-Path $PSScriptRoot 'hub-color.ps1')
. (Join-Path $PSScriptRoot 'hub-widgets.ps1')
. (Join-Path $PSScriptRoot 'hub-keys.ps1')
. (Join-Path $PSScriptRoot 'hub-perf.ps1')

# ---- plugin manager
function Show-Plugins {
    $ui.plugins.Items.Clear()
    foreach ($p in Get-NexusPlugins) {
        $card = New-Object Windows.Controls.StackPanel
        $state = if ($p.enabled) { 'on' } else { 'off' }
        $null = $card.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = "$($p.name)  $($p.version)  ($state)"; FontWeight = 'SemiBold' }))
        $null = $card.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $p.description; TextWrapping = 'Wrap'; Opacity = 0.65 }))
        $null = $ui.plugins.Items.Add((New-Object Windows.Controls.ListBoxItem -Property @{ Content = $card; Tag = $p; Padding = '12'; Margin = '0,0,0,6' }))
    }
}
# Loads or unloads a plugin's widget skins in a running Rainmeter.
function Switch-Skins($p, [bool]$on) {
    if (-not (Running Rainmeter) -or -not @($p.widgets).Count) { return }
    if ($on) { Update-Skins { param($plugin) foreach ($w in @($plugin.widgets)) { Show-Widget $w.name } } $p; return }
    foreach ($w in @($p.widgets)) { Start-Process $rm -ArgumentList "[!DeactivateConfig NexusOS\$(Get-NexusSkinName $w.name)]" }
    Start-Sleep -Milliseconds 500
}
$ui.addPlugin.Add_Click({ Try-Do {
    $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = 'NexusOS plugin|*.nexusplugin' }
    if (-not $d.ShowDialog()) { return }
    $p = Test-NexusPlugin (Read-Limited $d.FileName 32768) @(Get-Apps | ForEach-Object id)
    Install-NexusPlugin $p
    Switch-Skins $p $true
    Show-Plugins
} })
$ui.togglePlugin.Add_Click({ Try-Do {
    if (-not $ui.plugins.SelectedItem) { return }
    $p = $ui.plugins.SelectedItem.Tag
    $on = -not $p.enabled
    if (-not $on) { Switch-Skins $p $false }
    Set-NexusPluginState $p $on
    if ($on) { Switch-Skins $p $true }
    Show-Plugins
} })
$ui.dropPlugin.Add_Click({ Try-Do {
    if (-not $ui.plugins.SelectedItem) { return }
    $p = $ui.plugins.SelectedItem.Tag
    if ($p.enabled) { Switch-Skins $p $false }
    Remove-NexusPlugin $p
    Show-Plugins
} })

. (Join-Path $PSScriptRoot 'hub-quick.ps1')
. (Join-Path $PSScriptRoot 'hub-desktop.ps1')

$ui.tabs.Add_SelectionChanged({ param($s, $e)
    if ($e.Source -ne $s) { return }
    Try-Do {
        Stop-Recording
        $tab = [string]$s.SelectedItem.Header
        if ($tab -eq 'Quick settings') { Show-Quick }
        if ($tab -eq 'Desktop') { Show-DesktopPage }
        if ($tab -eq 'Notifications') { Show-Notifications }
        if ($tab -eq 'Widgets') { Show-Desk }
        if ($tab -eq 'Shortcuts') { Show-Keys }
        if ($tab -eq 'Themes') { Show-Gallery }
        if ($tab -eq 'Plugins') { Show-Plugins }
        if ($tab -eq 'Performance') { Start-Perf } else { Stop-Perf }
        Animate $s.SelectedItem.Content
    }
})
$start = Get-Theme
Set-Accent $start.accent
Show-Theme $start
$window.Add_Closed({ Stop-Recording; Stop-Perf })
# An error in a click must not take down the process the Hub shares with the launcher.
$window.Dispatcher.Add_UnhandledException({ param($s, $e) $e.Handled = $true })
$null = $window.ShowDialog()
[Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown()
$mutex.ReleaseMutex(); $mutex.Dispose()
