# Setup shown at the first start, dot-sourced by balanced.ps1. Three pages; closing it at any point counts as done,
# so it never comes back on its own.
$script:wizard = $null

function Show-Wizard {
    $window = [Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
    Title="NexusOS Setup" Width="520" Height="420" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" Background="#0E0D14">
  <DockPanel Margin="24">
    <DockPanel DockPanel.Dock="Bottom" LastChildFill="False"><Button Name="back" Content="Back" DockPanel.Dock="Left"/><Button Name="next" Content="Next" DockPanel.Dock="Right" Margin="0"/></DockPanel>
    <Grid>
      <StackPanel Name="page1">
        <TextBlock Text="Welcome to NexusOS" FontSize="20" FontWeight="SemiBold"/>
        <TextBlock TextWrapping="Wrap" Margin="0,12,0,0" Text="A desktop on top of Windows. Nothing is replaced: leaving NexusOS puts your taskbar and wallpaper back."/>
        <TextBlock TextWrapping="Wrap" Margin="0,16,0,0" Text="Alt+D: search apps and files.&#10;Alt+1 to Alt+4: workspaces.&#10;Gear on the top bar: all settings."/>
        <TextBlock TextWrapping="Wrap" Margin="0,16,0,0" FontWeight="SemiBold" Text="Emergency exit: Ctrl+Alt+Shift+Q. It works even when something is stuck."/>
      </StackPanel>
      <StackPanel Name="page2" Visibility="Collapsed">
        <TextBlock Text="Look" FontSize="20" FontWeight="SemiBold"/>
        <TextBlock Text="Theme" Margin="0,14,0,4" Opacity="0.65"/>
        <ComboBox Name="theme" Width="220" HorizontalAlignment="Left"/>
        <CheckBox Name="auto" Content="Follow the Windows light or dark setting (Paper and Violet)" Foreground="#ECEAF4" Margin="0,16,0,0"/>
      </StackPanel>
      <StackPanel Name="page3" Visibility="Collapsed">
        <TextBlock Text="Privacy" FontSize="20" FontWeight="SemiBold"/>
        <CheckBox Name="clip" Content="Keep clipboard history" Foreground="#ECEAF4" Margin="0,16,0,6"/>
        <TextBlock TextWrapping="Wrap" Opacity="0.65" Text="Off unless you tick it. Copied text stays in memory only and is forgotten after 30 minutes. A password that a program does not mark as private would be kept for that long."/>
        <TextBlock TextWrapping="Wrap" Margin="0,18,0,0" Opacity="0.65" Text="NexusOS does not start with Windows. Start it from the Start menu when you want it."/>
      </StackPanel>
    </Grid>
  </DockPanel>
</Window>
'@)
    $window.Resources.MergedDictionaries.Add([Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui.xaml'))))
    $w = @{ window = $window; step = 1 }
    foreach ($n in 'back', 'next', 'page1', 'page2', 'page3', 'theme', 'auto', 'clip') { $w[$n] = $window.FindName($n) }
    $script:wizard = $w
    $w.theme.ItemsSource = @(Get-ChildItem $themeStore -Filter *.nexustheme -ErrorAction SilentlyContinue | ForEach-Object BaseName)
    $w.auto.IsChecked = $script:settings.auto.on
    $w.clip.IsChecked = $script:settings.clipboard
    $w.back.IsEnabled = $false
    $w.back.Add_Click({ Show-WizardPage ($script:wizard.step - 1) })
    $w.next.Add_Click({
        if ($script:wizard.step -lt 3) { Show-WizardPage ($script:wizard.step + 1); return }
        $s = Get-NexusSettings
        $s.auto.on = [bool]$script:wizard.auto.IsChecked
        $s.clipboard = [bool]$script:wizard.clip.IsChecked
        Save-NexusSettings $s
        $picked = [string]$script:wizard.theme.SelectedItem
        if ($picked -and -not $s.auto.on) {
            try { $null = Set-ThemeFiles (Read-Limited (Join-Path $themeStore "$picked.nexustheme")) } catch { Write-Trace "setup theme: $($_.Exception.Message)" }
            Update-Skin
        }
        $script:wizard.window.Close()
    })
    $window.Add_Closed({
        $s = Get-NexusSettings; $s.setup = $true; Save-NexusSettings $s
        $script:wizard = $null
        Set-Content (Join-Path $PSScriptRoot 'settings.flag') '1'
    })
    $window.Show(); $null = $window.Activate()
}
function Show-WizardPage($step) {
    $w = $script:wizard; $w.step = $step
    foreach ($n in 1..3) { $w["page$n"].Visibility = if ($n -eq $step) { 'Visible' } else { 'Collapsed' } }
    $w.back.IsEnabled = $step -gt 1
    $w.next.Content = if ($step -eq 3) { 'Finish' } else { 'Next' }
}
