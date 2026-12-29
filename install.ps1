# Installs NexusOS (balanced mode) for the current user. -Package builds the zip to give to someone else.
# -Uninstall removes what was installed. Sign-in startup is never added.
param([string]$Target = (Join-Path $env:USERPROFILE 'NexusOS'), [switch]$Package, [switch]$Uninstall, [switch]$NoShortcuts, [switch]$SkipDeps)
$ErrorActionPreference = 'Stop'
# Only these ship. Personal data (app and file lists, widgets, wallpaper records, Rainmeter.ini) never does.
$ship = @(
    'LICENSE', 'install.ps1', 'Install NexusOS.cmd', 'Start balanced.cmd', 'Stop desktop.cmd', 'VERSION', 'docs\SDK.md', 'docs\TESTING.md', 'INSTALL.txt', 'CHANGELOG.md', 'docs\examples', 'themes\Ember.nexustheme', 'themes\Graphite.nexustheme', 'themes\Ice.nexustheme', 'themes\Mint.nexustheme', 'themes\Paper.nexustheme', 'themes\Rose.nexustheme', 'themes\Terminal.nexustheme', 'themes\Violet.nexustheme', 'third-party\NOTICES.txt', 'third-party\Rainmeter-LICENSE.txt', 'third-party\GlazeWM-LICENSE.md', 'third-party\rainmeter-notices'
    'desktop\apply.ps1', 'desktop\balanced.ps1', 'desktop\core.ps1', 'desktop\emergency-shortcut.ps1', 'desktop\glazewm.yaml', 'desktop\guard.ps1', 'desktop\hub.ps1', 'desktop\hub-widgets.ps1', 'desktop\hub-keys.ps1', 'desktop\hub-perf.ps1', 'desktop\hub-color.ps1', 'desktop\hub-quick.ps1', 'desktop\search.ps1', 'desktop\dock-menu.ps1', 'desktop\settings.ps1', 'desktop\theme.ps1', 'desktop\extras.ps1', 'desktop\hub-desktop.ps1', 'desktop\ui.xaml', 'desktop\backup.ps1', 'desktop\quick.ps1', 'desktop\wizard.ps1', 'desktop\ipc.ps1', 'desktop\profile.ps1', 'desktop\notify.ps1'
    'desktop\icons.ps1', 'desktop\launcher.ps1', 'desktop\make-config.ps1', 'desktop\recover.ps1', 'desktop\skins.ps1', 'desktop\stop.ps1', 'desktop\taskbar.ps1', 'desktop\widgets.ps1', 'desktop\test.ps1'
    'wallpapers\violet.png', 'rainmeter\Rainmeter.exe', 'rainmeter\Rainmeter.dll', 'rainmeter\Rainmeter.exe.config', 'rainmeter\Languages'
)
function Copy-Shipped($to) {
    foreach ($item in $ship) {
        $from = Join-Path $PSScriptRoot $item
        # A clean default goes out, never your own config with your folder, keys and colors in it.
        $default = Join-Path $PSScriptRoot 'desktop\glazewm.default.yaml'
        if ($item -eq 'desktop\glazewm.yaml' -and (Test-Path -LiteralPath $default)) { $from = $default }
        if (-not (Test-Path -LiteralPath $from)) { throw "Missing from this copy: $item" }
        $dest = Join-Path $to $item
        if (Test-Path -LiteralPath $from -PathType Container) {
            $null = New-Item -ItemType Directory -Force $dest
            Copy-Item (Join-Path $from '*') $dest -Recurse -Force
        } else {
            $null = New-Item -ItemType Directory -Force (Split-Path $dest)
            # An upgrade keeps your shortcuts.
            if ($item -eq 'desktop\glazewm.yaml' -and (Test-Path -LiteralPath $dest)) { continue }
            Copy-Item -LiteralPath $from $dest -Force
        }
    }
}
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'NexusOS'

if ($Package) {
    & powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File (Join-Path $PSScriptRoot 'desktop\test.ps1')
    if ($LASTEXITCODE) { throw 'Self-check failed; no package built.' }
    $stage = Join-Path $env:TEMP "nexus-package-$PID"
    Copy-Shipped $stage
    $zip = Join-Path $PSScriptRoot "NexusOS-$(Get-Content (Join-Path $PSScriptRoot 'VERSION')).zip"
    Compress-Archive (Join-Path $stage '*') $zip -Force
    Remove-Item $stage -Recurse -Force
    # Nothing from this PC or its user may be in the package.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    $found = @(foreach ($entry in $archive.Entries) {
        $name = $entry.FullName -replace '/', '\'
        if (-not $name -or $name.EndsWith('\')) { continue }
        if (-not @($ship | Where-Object { $name -eq $_ -or $name.StartsWith("$_\") }).Count) { "$name is not on the list" }
        if ($name -match '\.(dll|exe|zip|png)$' -or $name -match '^(third-party|rainmeter)\\') { continue }
        $reader = New-Object IO.StreamReader($entry.Open())
        $text = $reader.ReadToEnd(); $reader.Close()
        if ($text -match "[\\/]Users[\\/]$([regex]::Escape($env:USERNAME))\b" -or $text -match [regex]::Escape($env:COMPUTERNAME)) { "$name names this PC or its user" }
        if ($text -match '[\w.+-]+@[\w-]+\.(com|net|org)\b') { "$name holds an e-mail address" }
    })
    $archive.Dispose()
    if ($found) { Remove-Item $zip; throw "Package not built: $($found -join '; ')" }
    # GPL: whoever gets the binaries must be able to get the source from the same place.
    return "Built $zip. Share it together with third-party\rainmeter-5.0.3.5430-source.zip."
}
if ($Uninstall) {
    $here = $PSScriptRoot
    # The marker keeps this from ever deleting a folder the installer did not make.
    if (-not (Test-Path (Join-Path $here 'installed.txt'))) { throw 'This folder was not created by the installer. Nothing removed.' }
    if ((Read-Host "Delete $here, including your widgets, themes and plugins? (y/n)") -ne 'y') { return }
    & (Join-Path $here 'desktop\stop.ps1')
    Start-Sleep 2
    & (Join-Path $here 'desktop\emergency-shortcut.ps1') -Remove
    $stop = Join-Path $menu 'Stop NexusOS.lnk'
    if ((Test-Path $stop) -and (New-Object -ComObject WScript.Shell).CreateShortcut($stop).Arguments.Contains($here)) { Remove-Item $menu -Recurse -Force }
    Set-Location $env:TEMP
    Remove-Item $here -Recurse -Force
    return 'NexusOS removed. GlazeWM was left installed.'
}

$Target = [IO.Path]::GetFullPath($Target)
if ($Target.TrimEnd('\') -eq $PSScriptRoot.TrimEnd('\')) { throw 'This is the installed copy. Run the installer from the unzipped download.' }
if ((Test-Path $Target) -and (Get-ChildItem $Target -Force) -and -not (Test-Path (Join-Path $Target 'installed.txt'))) { throw "$Target exists and is not a NexusOS install." }
if (-not $SkipDeps -and -not (Test-Path 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe')) {
    'Installing GlazeWM (signed, from winget)...'
    winget install --id glzr-io.glazewm -e --version 3.10.1 --accept-package-agreements --accept-source-agreements
    if (-not (Test-Path 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe')) { throw 'GlazeWM did not install.' }
}
# An upgrade over a running copy would find its files locked.
if (Test-Path (Join-Path $Target 'desktop\stop.ps1')) { & (Join-Path $Target 'desktop\stop.ps1') | Out-Null; Start-Sleep 2 }
Copy-Shipped $Target
Set-Content (Join-Path $Target 'installed.txt') (Get-Date -Format s)
# The config carries the folder it was written in; point it at this one.
$yaml = Join-Path $Target 'desktop\glazewm.yaml'
# GlazeWM cannot take quoted paths, so a folder with spaces needs its short 8.3 name.
$path = $Target
if ($path -match ' ') { $path = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($path).ShortPath }
$text = [IO.File]::ReadAllText($yaml) -replace '[A-Za-z]:/Users/[^''\r\n]*?/NexusOS/desktop', (($path -replace '\\', '/') + '/desktop')
[IO.File]::WriteAllText($yaml, $text)
if (-not $NoShortcuts) {
    $null = New-Item -ItemType Directory -Force $menu
    $shell = New-Object -ComObject WScript.Shell
    $run = '-NoProfile -ExecutionPolicy RemoteSigned '
    # Straight to the 32-bit PowerShell NexusOS runs in, which saves starting a second one.
    $host32 = "$env:windir\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"
    if (-not (Test-Path $host32)) { $host32 = 'powershell.exe' }
    foreach ($s in @(
            @('NexusOS', "$run-WindowStyle Hidden -File ""$Target\desktop\guard.ps1"" -Balanced"),
            @('Stop NexusOS', "$run-WindowStyle Hidden -File ""$Target\desktop\stop.ps1"""),
            @('Uninstall NexusOS', "$run-NoExit -File ""$Target\install.ps1"" -Uninstall"))) {
        $link = $shell.CreateShortcut((Join-Path $menu "$($s[0]).lnk"))
        $link.TargetPath = $(if ($s[0] -eq 'NexusOS') { $host32 } else { 'powershell.exe' }); $link.Arguments = $s[1]; $link.WorkingDirectory = $env:USERPROFILE; $link.Save()
    }
    & (Join-Path $Target 'desktop\emergency-shortcut.ps1') | Out-Null
}
"Installed to $Target. Start it from the Start menu: NexusOS."
