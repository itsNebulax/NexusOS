# Self-check for the widget format: hostile input must be rejected or made harmless.
. (Join-Path $PSScriptRoot 'widgets.ps1')
$failed = 0
function Check($label, $ok) { if (-not $ok) { "FAIL $label"; $script:failed++ } }
function Rejects($w) { try { $null = Test-NexusWidget $w @('known.app'); $false } catch { $true } }
Check 'path in name' (Rejects @{ name = '..\x'; type = 'text' })
Check 'bracket in name' (Rejects @{ name = 'a]b'; type = 'text' })
Check 'unknown type' (Rejects @{ name = 'a'; type = 'run' })
Check 'unknown app' (Rejects @{ name = 'a'; type = 'shortcut'; target = 'cmd.exe' })
Check 'format injection' (Rejects @{ name = 'a'; type = 'clock'; format = '%H] [x' })
Check 'long text' (Rejects @{ name = 'a'; type = 'text'; text = 'x' * 121 })
$t = Test-NexusWidget @{ name = 'a'; type = 'text'; text = '[!Quit] #CLI# "x" %1'; extra = 'y' } @()
Check 'text cleaned' ($t.text -notmatch '[\[\]#%"]')
Check 'extra fields dropped' (-not $t.PSObject.Properties['extra'])
Check 'good shortcut' (-not (Rejects @{ name = 'Calc'; type = 'shortcut'; target = 'known.app' }))
. (Join-Path $PSScriptRoot 'core.ps1')
function Throws($code) { try { $null = & $code; $false } catch { $true } }
Check 'reserved file name' (Rejects @{ name = 'CON'; type = 'text' })
$yaml = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'glazewm.yaml'))
$keys = @(Get-NexusShortcuts $yaml | ForEach-Object keys)
Check 'shortcuts found' ($keys.Count -gt 30)
Check 'unchanged save keeps the file' ((Set-NexusShortcuts $yaml $keys) -ceq $yaml)
$new = @($keys); $new[0] = 'ctrl+alt+f9'
Check 'rebind written' (@(Get-NexusShortcuts (Set-NexusShortcuts $yaml $new))[0].keys -eq 'ctrl+alt+f9')
foreach ($bad in 'd', 'shift+d', "alt+d'] ", 'alt+f4', 'shift+alt+ctrl+q', '') { $new[0] = $bad; Check "bad key '$bad'" (Throws { Test-NexusKeys $new }) }
$new[0] = $new[1]; Check 'duplicate key' (Throws { Test-NexusKeys $new })
Check 'hotkey numbers' ((Get-NexusHotkey 'alt+d') -join ',' -eq '1,68')
# Plugins run against a throwaway folder, never the real one.
$temp = Join-Path $env:TEMP "nexus-test-$PID"
$store = "$temp\widgets"; $skins = "$temp\skins"; $themeStore = "$temp\themes"; $pluginStore = "$temp\plugins"
$p = Test-NexusPlugin (Read-Limited (Join-Path $PSScriptRoot '..\docs\examples\starter.nexusplugin') 32768) @()
Install-NexusPlugin $p
Check 'plugin installed' ((Test-Path "$store\Greeting.json") -and (Test-Path "$themeStore\Starter pack.nexustheme"))
Check 'second install refused' (Throws { Install-NexusPlugin $p })
Set-NexusPluginState $p $false; Check 'disabled' (-not (Test-Path "$store\Greeting.json"))
Set-NexusPluginState $p $true; Check 'enabled' (Test-Path "$store\Greeting.json")
Remove-NexusPlugin $p; Check 'removed' (-not (Get-ChildItem $temp -Recurse -File))
Save-NexusWidget (Test-NexusWidget @{ name = 'Greeting'; type = 'text'; text = 'mine' } @())
Check 'never overwrites a widget' (Throws { Install-NexusPlugin $p })
Check 'no half install' (-not (Test-Path "$pluginStore\Starter pack.json"))
Check 'command in plugin' (Throws { Test-NexusPlugin @{ nexusPlugin = 1; name = 'x'; version = '1'; widgets = @(@{ name = 'y'; type = 'run' }) } @() })
Remove-NexusWidget 'Greeting'
Install-NexusPlugin $p; Set-NexusPluginState $p $false
Save-NexusWidget (Test-NexusWidget @{ name = 'Greeting'; type = 'text'; text = 'mine' } @())
Check 'enable keeps my widget' (Throws { Set-NexusPluginState $p $true })
Remove-NexusPlugin $p
Check 'remove keeps my widget' ((Get-Content "$store\Greeting.json" -Raw) -match 'mine')
Check 'create over a widget refused' (Throws { Test-WidgetFree 'Greeting' })
Remove-Item $temp -Recurse -Force
# Positions survive a Rainmeter that never saved them.
$root = Join-Path $env:TEMP "nexus-pos-$PID"; $null = New-Item -ItemType Directory -Force "$root\rainmeter"
$positionFile = "$root\rainmeter\positions.json"
if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) {
    [IO.File]::WriteAllText("$root\rainmeter\Rainmeter.ini", "[NexusOS\Clock]`r`nWindowX=1`r`nWindowY=2`r`n", [Text.Encoding]::Unicode)
    [IO.File]::WriteAllText($positionFile, '{"NexusOS\\Clock":[300,200],"..\\bad":[1,1]}')
    Restore-Positions
    Check 'position restored' ((Get-SkinPosition 'NexusOS\Clock') -join ',' -eq '300,200')
    Check 'foreign section ignored' (-not (Select-String -Path "$root\rainmeter\Rainmeter.ini" -SimpleMatch 'bad' -Quiet))
}
if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) {
    $store = "$root\widgets"
    Set-SkinPosition 'NexusOS\Clock' 1182 46
    Set-Content "$root\rainmeter\screen.txt" '1366x768'
    Move-ToScreen 1920 1080
    Check 'follows the right edge' ((Get-SkinPosition 'NexusOS\Clock') -join ',' -eq '1736,46')
    Move-ToScreen 1366 768
    Check 'and comes back' ((Get-SkinPosition 'NexusOS\Clock') -join ',' -eq '1182,46')
}
Remove-Item $root -Recurse -Force

# Settings are untrusted text on the way in, and a scale of 1 must not change a skin.
$bad = '{"workspaces":{"1":{"name":"a[!Quit]","icon":"x","wallpaper":"C:\\a.exe"}},"pins":[{"id":"x\"] [y","name":"n"},{"id":"ok.app","name":"Ok [1]"}],"scale":{"..\\x":1.5,"NexusOS\\Clock":9},"auto":{"light":"..\\up"}}' | ConvertFrom-Json
$clean = Test-NexusSettings $bad
Check 'workspace name cleaned' ($clean.workspaces.'1'.name -eq 'aQuit')
Check 'icon and wallpaper rejected' (-not $clean.workspaces.'1'.icon -and -not $clean.workspaces.'1'.wallpaper)
Check 'bad pin dropped' (@($clean.pins).Count -eq 1 -and $clean.pins[0].name -eq 'Ok  1')
Check 'bad scale dropped' (-not $clean.scale.PSObject.Properties.Name)
Check 'theme name checked' ($clean.auto.light -eq 'Paper')
Check 'defaults' (@((Test-NexusSettings $null).pins).Count -eq 4)
$ini = "[P]`r`nShape=Rectangle 0.5,0.5,100,50,12 | Fill Color #Bg#`r`nX=12`r`nW=(#W#-4)`r`nFontSize=10`r`n"
Check 'scale 1 is identical' ((Set-SkinScale $ini 1.0) -ceq $ini)
$big = Set-SkinScale $ini 1.5
Check 'scaled' ($big -match 'Rectangle 0.8,0.8,150,75,18 \|' -and $big -match 'X=18' -and $big -match 'W=\(#W#-4\)' -and $big -match 'FontSize=15')

Check 'scaled difference' ((Set-SkinScale "Shape=Rectangle 0.5,0.5,(176-1),(82-1),12 | Fill" 1.5) -match 'Rectangle 0.8,0.8,262.5,121.5,18 \|')

# Walking GlazeWM's tree must end, also with split containers and empty ones.
$tree = '{"type":"workspace","children":[{"type":"window","id":"a"},{"type":"split","children":[{"type":"window","id":"b"},{"type":"split","children":[]}]}]}' | ConvertFrom-Json
function Get-Leaves { }
$walker = [regex]::Match([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'extras.ps1')), '(?ms)^function Get-Leaves.*?^\}').Value
Invoke-Command ([scriptblock]::Create("$walker; Get-Leaves `$args[0] | ForEach-Object id")) -ArgumentList $tree -OutVariable ids | Out-Null
Check 'layout tree walk' (($ids -join ',') -eq 'a,b')

# A backup round trip, on a throwaway folder. A hostile one changes nothing.
$real = $PSScriptRoot
. (Join-Path $real 'backup.ps1')
$root = Join-Path $env:TEMP "nexus-backup-$PID"
$store = "$root\widgets"; $skins = "$root\skins"; $themeStore = "$root\themes"; $pluginStore = "$root\plugins"
$settingsFile = "$root\settings.json"; $positionFile = "$root\positions.json"; $themeFile = "$root\theme.inc"; $yamlFile = "$root\glazewm.yaml"
$null = New-Item -ItemType Directory -Force $themeStore, "$root\rainmeter"
Copy-Item (Join-Path $real 'glazewm.yaml') $yamlFile
Copy-Item (Join-Path $real '..\themes\Violet.nexustheme') $themeStore
# Writing a theme also edits the GlazeWM config and wallpaper choice beside the real script; not wanted here.
function Set-ThemeFiles($t) { Test-NexusTheme $t }
Save-NexusWidget (Test-NexusWidget @{ name = 'Note'; type = 'text'; text = 'kept' } @())
$s = Get-NexusSettings; $s.clipboard = $true; $s.workspaces.'1'.name = 'Home'; Save-NexusSettings $s
Save-NexusBackup "$root\a.nexusbackup"
Remove-NexusWidget 'Note'
$s = Get-NexusSettings; $s.clipboard = $false; $s.workspaces.'1'.name = 'Other'; Save-NexusSettings $s
$done = Restore-NexusBackup "$root\a.nexusbackup" @()
Check 'backup brings widgets and settings back' ((Test-Path "$store\Note.json") -and (Get-NexusSettings).workspaces.'1'.name -eq 'Home')
Check 'restore never turns the clipboard on' (-not (Get-NexusSettings).clipboard)
Check 'state saved before restoring' (@(Get-ChildItem "$root\backups").Count -eq 1)
Check 'nothing skipped' (-not $done.skipped)
$hostile = Get-Content "$root\a.nexusbackup" -Raw | ConvertFrom-Json
$hostile.themes = @(@{ name = '..\up'; data = $hostile.theme })
[IO.File]::WriteAllText("$root\b.nexusbackup", (ConvertTo-Json $hostile -Depth 8))
$s = Get-NexusSettings; $s.workspaces.'1'.name = 'Mine'; Save-NexusSettings $s
Check 'hostile backup refused' (Throws { Restore-NexusBackup "$root\b.nexusbackup" @() })
Check 'and nothing written' ((Get-NexusSettings).workspaces.'1'.name -eq 'Mine')
Remove-Item $root -Recurse -Force

# Saver and load decisions, and the new settings.
foreach ($name in 'Update-Load', 'Test-Saver') { $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $real 'profile.ps1'), [ref]$null, [ref]$null); . ([scriptblock]::Create($ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $false).Extent.Text)) }
$script:hot = 0; $script:busyPc = $false
Update-Load 95; Update-Load 95; Check 'two high readings are not busy' (-not $script:busyPc)
Update-Load 95; Check 'three are' $script:busyPc
Update-Load 70; Check 'stays busy until well below' $script:busyPc
Update-Load 40; Check 'calm again' (-not $script:busyPc)
Check 'saver modes' ((Test-Saver 'auto' $true $false) -and (Test-Saver 'auto' $false $true) -and -not (Test-Saver 'auto' $false $false) -and -not (Test-Saver 'off' $true $true) -and (Test-Saver 'on' $false $false))
$odd = Test-NexusSettings ('{"float":["notepad","a''] x","notepad"],"saver":"turbo"}' | ConvertFrom-Json)
Check 'float list and saver checked' (@($odd.float).Count -eq 1 -and $odd.saver -eq 'auto' -and $odd.autoTile)

# A window covers the screen only when it reaches all four edges.
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $real 'balanced.ps1'), [ref]$null, [ref]$null)
. ([scriptblock]::Create($ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-Covers' }, $false).Extent.Text))
$screen = @{ X = 0; Y = 0; Right = 1366; Bottom = 768 }
Check 'fullscreen covers' ((Test-Covers @{ L = 0; T = 0; R = 1366; B = 768 } $screen) -and (Test-Covers @{ L = -8; T = -8; R = 1374; B = 776 } $screen))
Check 'tiled window does not' (-not (Test-Covers @{ L = 8; T = 44; R = 1358; B = 700 } $screen))

# Clipboard entries expire and can be cleared.
$clips = New-Object Collections.Generic.List[object]; $list = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $real 'extras.ps1'), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in 'Add-Clip', 'Remove-OldClips', 'Clear-Clips' }, $false)) { . ([scriptblock]::Create($f.Extent.Text)) }
$settings = @{ clipMinutes = 10 }
Add-Clip 'a'; Add-Clip 'b'; Add-Clip 'a'
Check 'no duplicates, newest first' (($clips.text -join ',') -eq 'a,b')
$clips[1].at = [DateTime]::UtcNow.AddMinutes(-11); Remove-OldClips
Check 'old copy expires' (($clips.text -join ',') -eq 'a')
Clear-Clips; Check 'cleared' ($clips.Count -eq 0)
Check 'clipboard off by default' (-not (Test-NexusSettings $null).clipboard -and (Test-NexusSettings $null).clipMinutes -eq 30)

# Every script another one loads has to be in the package.
$installer = [IO.File]::ReadAllText((Join-Path $real '..\install.ps1'))
foreach ($file in Get-ChildItem $real -Filter *.ps1) { Check "$($file.Name) ships" ($installer.Contains("desktop\$($file.Name)")) }

$default = Join-Path $real 'glazewm.default.yaml'
if (Test-Path $default) { Check 'default config names nobody' (-not (Select-String -Path $default -Pattern 'Users/(?!NAME/)')) }

# The Hub's styles must at least load.
Add-Type -AssemblyName PresentationFramework
Check 'ui.xaml loads' (-not (Throws { [Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ui.xaml'))) }))

# A syntax error in a script that only runs at start-up would otherwise ship unnoticed.
foreach ($file in Get-ChildItem $PSScriptRoot -Filter *.ps1) {
    $errors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$errors)
    Check "syntax of $($file.Name)" (-not $errors)
}
if ($failed) { exit 1 } else { 'PASS widgets, shortcuts, plugins, syntax' }
