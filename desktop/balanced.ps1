# Balanced mode interface. Dot-sourced by guard.ps1, which supplies $cli, $rm and repairs afterwards.
# The launcher and its key come first: everything slower runs after, with key presses still being served.
. (Join-Path $PSScriptRoot 'launcher.ps1') -Resident
. (Join-Path $PSScriptRoot 'core.ps1')
. (Join-Path $PSScriptRoot 'dock-menu.ps1')
. (Join-Path $PSScriptRoot 'extras.ps1')
. (Join-Path $PSScriptRoot 'quick.ps1')
# Like Start-Sleep, but key presses are still handled.
function Wait-Ui($ms) {
    $frame = New-Object Windows.Threading.DispatcherFrame
    $wait = New-Object Windows.Threading.DispatcherTimer
    $wait.Interval = [TimeSpan]::FromMilliseconds($ms)
    $wait.Add_Tick({ $wait.Stop(); $frame.Continue = $false }.GetNewClosure())
    $wait.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
}
$script:busy = $false
$script:ending = $false
$script:released = $false
Add-Type -Name Key -Namespace Nexus -MemberDefinition '[DllImport("user32.dll")] public static extern bool RegisterHotKey(System.IntPtr h, int id, uint mods, uint key); [DllImport("user32.dll")] public static extern bool UnregisterHotKey(System.IntPtr h, int id); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr h); [DllImport("user32.dll")] public static extern bool PostMessage(System.IntPtr h, uint m, System.IntPtr w, System.IntPtr l); [DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();'
# The screen being worked on: the one holding the window that has the keyboard.
function Get-ActiveScreen { [Windows.Forms.Screen]::FromHandle([Nexus.Key]::GetForegroundWindow()) }
# Screens are measured in pixels, windows in units that shrink with display scaling.
function Get-UnitScale { [Windows.SystemParameters]::PrimaryScreenWidth / [Windows.Forms.Screen]::PrimaryScreen.Bounds.Width }
# Skins reset to their defaults when redrawn, so the bar and dock are filled in again.
function Update-Skin { Send-Bang '[!RefreshApp]'; Wait-Ui 600; Show-Bars; Update-Bar }
# Hands bangs to the running Rainmeter in one window message, instead of starting a second Rainmeter.exe each time.
Add-Type -Name Rain -Namespace Nexus -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] struct Copy { public System.IntPtr Kind; public int Size; public System.IntPtr Text; }
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern System.IntPtr FindWindow(string cls, string title);
[DllImport("user32.dll")] static extern System.IntPtr SendMessageTimeout(System.IntPtr h, uint m, System.IntPtr w, ref Copy c, uint flags, uint ms, out System.IntPtr result);
public static bool Bang(string bangs) {
    var target = FindWindow("DummyRainWClass", null);
    if (target == System.IntPtr.Zero) return false;
    var data = new Copy { Kind = (System.IntPtr)1, Size = (bangs.Length + 1) * 2, Text = Marshal.StringToHGlobalUni(bangs) };
    System.IntPtr result;
    var sent = SendMessageTimeout(target, 0x4A, System.IntPtr.Zero, ref data, 2, 1000, out result) != System.IntPtr.Zero;
    Marshal.FreeHGlobal(data.Text);
    return sent;
}
'@
function Send-Bang($bangs) { if (-not [Nexus.Rain]::Bang([string]$bangs)) { Start-Process $rm -ArgumentList $bangs } }

# The Hub runs on its own thread inside this process: it opens without starting PowerShell and shares
# the loaded libraries, while a busy or failing Hub cannot stall the launcher.
$script:hub = $null
function Close-HubJob {
    if (-not $script:hub -or -not $script:hub.run.IsCompleted) { return }
    try { $null = $script:hub.shell.EndInvoke($script:hub.run) } catch { Write-Trace "hub failed: $($_.Exception.Message)" }
    foreach ($problem in $script:hub.shell.Streams.Error) { Write-Trace "hub: $problem" }
    $script:hub.shell.Dispose(); $script:hub.space.Dispose(); $script:hub = $null
    [GC]::Collect()
    # A shortcut recording the Hub did not finish.
    $flag = Join-Path $PSScriptRoot 'recording.flag'
    if (Test-Path $flag) { Remove-Item $flag; $null = & $cli command wm-disable-binding-mode --name record }
}
function Open-Hub {
    Close-HubJob
    if ($script:hub) { $null = [Nexus.Key]::SetForegroundWindow([Nexus.Rain]::FindWindow($null, 'Nexus Hub')); return }
    $space = [runspacefactory]::CreateRunspace()
    $space.ApartmentState = 'STA'; $space.ThreadOptions = 'ReuseThread'; $space.Open()
    $shell = [powershell]::Create(); $shell.Runspace = $space
    $null = $shell.AddCommand((Join-Path $PSScriptRoot 'hub.ps1'))
    $script:hub = @{ shell = $shell; space = $space; run = $shell.BeginInvoke() }
    Write-Trace 'hub opening'
}
# The bar asks for things by writing one value into this file, which takes no new process.
$signal = Join-Path $PSScriptRoot '..\rainmeter\Skins\NexusOS\@Resources\signal.inc'
$script:signalTime = $null
function Read-Signal {
    $time = [IO.File]::GetLastWriteTimeUtc($signal)
    if ($time -eq $script:signalTime) { return }
    $script:signalTime = $time
    $asked = [regex]::Match((@(Get-Content $signal -ErrorAction SilentlyContinue) -join [char]10), '(?m)^Signal=(.+)$').Groups[1].Value.Trim()
    if (-not $asked) { return }
    "[Variables]`r`nSignal=" | Set-Content $signal -Encoding Unicode
    if ($asked -eq 'hub') { Open-Hub }
    elseif ($asked -match '^dock (\S+)$') { Show-DockMenu $matches[1] }
    elseif ($asked -match '^pin (\d)$') { Show-PinMenu ([int]$matches[1]) }
    elseif ($asked -eq 'quick') { Show-QuickPanel }
    elseif ($asked -eq 'stop') { Stop-NexusOS }
}
$handle = (New-Object Windows.Interop.WindowInteropHelper($window)).EnsureHandle()
[Windows.Interop.HwndSource]::FromHwnd($handle).AddHook([Windows.Interop.HwndSourceHook]{
    param($h, $message, $w, $l, [ref]$handled)
    if ($message -eq 0x0312) { Write-Trace 'key received'; Show-Launcher; $handled.Value = $true }
    # Signing out or restarting: taskbar auto-hide would otherwise outlive the session.
    elseif ($message -eq 0x031D) { Read-Clipboard }
    # Windows says a setting changed, which includes light or dark mode. Acted on from the timer.
    elseif ($message -eq 0x001A) { $script:themeDue = $true }
    elseif ($message -eq 0x0016 -and $w -ne [IntPtr]::Zero) { $script:ending = $true; Write-Trace 'session ending'; $null = & (Join-Path $PSScriptRoot 'taskbar.ps1') -Show }
    [IntPtr]::Zero
})
# The launcher's keys come from glazewm.yaml, so the Hub can change them.
function Register-LauncherKeys {
    foreach ($id in 1..4) { $null = [Nexus.Key]::UnregisterHotKey($handle, $id) }
    $s = Get-NexusShortcuts ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'glazewm.yaml'))) | Where-Object label -eq 'Search launcher'
    $id = 1
    foreach ($key in @($s.keys -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -First 4)) {
        $mods, $vk = Get-NexusHotkey $key
        if (-not [Nexus.Key]::RegisterHotKey($handle, $id++, $mods, $vk)) { Write-Error "$key is taken by another program." }
    }
}
Register-LauncherKeys
$null = [Nexus.Desk]::AddClipboardFormatListener($handle)
$script:themeDue = $false

Add-Type -AssemblyName System.Windows.Forms
$script:gaming = $false
function Update-Bar {
    $windows = @((& $cli query windows | ConvertFrom-Json).data.windows | Select-Object -First 9)
    $monitors = @((& $cli query monitors | ConvertFrom-Json).data.monitors)
    $active = $monitors.children | Where-Object hasFocus | Select-Object -First 1 -ExpandProperty name
    $screen = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    $d = 'NexusOS\Dock'
    $base = 12 + @($script:settings.pins).Count * 44
    Set-WorkspaceWallpaper $active
    $bangs = "[!SetVariableGroup Active $active NexusOS][!UpdateMeterGroup * NexusOS][!RedrawGroup NexusOS][!SetVariable Count $($windows.Count) $d]"
    # A bar on another monitor marks the workspace that monitor is showing, not the focused one.
    $extra = @([Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary })
    for ($k = 0; $k -lt [Math]::Min(3, $extra.Count); $k++) {
        $shown = $monitors | Where-Object { $_.x -eq $extra[$k].Bounds.X -and $_.y -eq $extra[$k].Bounds.Y } | ForEach-Object { $_.children } | Where-Object isDisplayed | Select-Object -First 1 -ExpandProperty name
        if ($shown) { $bar = "NexusOS\Bar$($k + 2)"; $bangs += "[!SetVariable Active $shown $bar][!UpdateMeter * $bar][!Redraw $bar]" }
    }
    for ($n = 1; $n -le 9; $n++) {
        $w = $windows[$n - 1]
        if (-not $w) { $bangs += "[!HideMeter Hi$n $d][!HideMeter Icon$n $d]"; continue }
        $key = $w.processName.ToLower() -replace '[^a-z0-9]', ''
        $image = $(if ($index.icons.$key) { Join-Path (Split-Path $data) ($index.icons.$key -replace '/', '\') })
        # Store apps all run inside ApplicationFrameHost, so match those by window title.
        if ($w.processName -eq 'ApplicationFrameHost') {
            $app = $index.apps | Where-Object { $_.icon -and $w.title.EndsWith($_.name) } | Select-Object -First 1
            if ($app) { $image = Join-Path (Split-Path $data) ($app.icon -replace '/', '\') }
        }
        # A window with no known icon gets a plain one instead of an empty slot.
        if (-not $image -or -not (Test-Path -LiteralPath $image)) { $image = Join-Path $PSScriptRoot '..\rainmeter\Skins\NexusOS\@Resources\app.png'; Write-Trace "no icon for $key" }
        $bangs += "[!SetVariable Img$n `"$image`" $d][!SetVariable Id$n $($w.id) $d][!SetVariable Tip$n $key $d][!SetVariable On$n $([int]$w.hasFocus) $d][!ShowMeter Hi$n $d][!ShowMeter Icon$n $d]"
    }
    $bangs += "[!UpdateMeasure * $d][!UpdateMeter * $d][!Redraw $d][!Move $([int](($screen.Width - $base - $windows.Count * 44) / 2)) $($screen.Height - 60) $d]"
    Send-Bang $bangs
}
# A bar on every other monitor; configs for unplugged ones are switched off.
function Show-Bars {
    $extra = @([Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary })
    $bangs = ''
    foreach ($n in 2..4) {
        if ($n - 2 -lt $extra.Count) {
            $b = $extra[$n - 2].Bounds
            $bangs += "[!ActivateConfig NexusOS\Bar$n Bar.ini][!Move $($b.X + 8) $($b.Y + 3) NexusOS\Bar$n][!ZPos 1 NexusOS\Bar$n]"
        } elseif (Test-Path (Join-Path $PSScriptRoot "..\rainmeter\Skins\NexusOS\Bar$n")) { $bangs += "[!DeactivateConfig NexusOS\Bar$n]" }
    }
    if ($bangs) { Send-Bang $bangs; Wait-Ui 300 }
}
function Set-Layout { $screen = [Windows.Forms.Screen]::PrimaryScreen.Bounds; Move-ToScreen $screen.Width $screen.Height }
function Start-Interface {
    Restore-Positions
    Set-Layout
    Start-Process $rm
    Wait-Ui 3000
    Show-Bars
}

# Icons come from a separate process so its memory is freed again.
# In the 64-bit PowerShell: a 32-bit one cannot see where running 64-bit programs live, or their icons.
$full = "$env:windir\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if (-not (Test-Path $full)) { $full = 'powershell' }
$script:scan = Start-Process $full -PassThru -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', ('"' + (Join-Path $PSScriptRoot 'icons.ps1') + '"')
& (Join-Path $PSScriptRoot 'skins.ps1')
Start-Interface
Update-Bar

# GlazeWM events, read without blocking so the launcher stays responsive.
function Start-Events {
    $info = New-Object Diagnostics.ProcessStartInfo $cli, 'sub --events focus_changed window_managed window_unmanaged workspace_activated workspace_deactivated pause_changed monitor_added monitor_removed monitor_updated'
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true; $info.RedirectStandardOutput = $true
    $script:sub = [Diagnostics.Process]::Start($info)
    $script:line = $sub.StandardOutput.ReadLineAsync()
}
# The power button. The taskbar comes back first; GlazeWM's exit then ends the guard, which repairs the rest.
function Stop-NexusOS {
    $script:ending = $true
    Send-Bang '[!HideGroup NexusOS][!HideGroup Widgets]'
    $null = & (Join-Path $PSScriptRoot 'taskbar.ps1') -Show
    $null = & $cli command wm-exit
}
function Get-Bounds { ([Windows.Forms.Screen]::AllScreens | ForEach-Object { "$($_.Bounds)" }) -join ';' }
function Receive-Event($text) {
    if ($text -match 'monitor_') { Write-Trace 'monitor event' }
    if ($text -match 'pause_changed') {
        # Gaming mode: while GlazeWM is paused, the interface is gone and the taskbar is back.
        $script:gaming = [bool](& $cli query paused | ConvertFrom-Json).data
        if ($script:gaming) { & $rm '!Quit'; Clear-Positions; & (Join-Path $PSScriptRoot 'taskbar.ps1') -Show | Out-Null }
        else { & (Join-Path $PSScriptRoot 'taskbar.ps1') | Out-Null; Start-Interface; $script:barDue = $true }
        return
    }
    # Restoring the taskbar at sign-out raises monitor events; acting on them would hide it again.
    # Events still arrive while GlazeWM is closing; acting on them would bring the bar back.
    if ($script:gaming -or $script:ending -or -not (Test-Wm)) { return }
    if (-not (Get-Process Rainmeter -ErrorAction SilentlyContinue)) { Start-Interface }
    elseif ($text -match 'monitor_' -and ($text -notmatch 'monitor_updated' -or (Get-Bounds) -ne $script:screens)) {
        # Moving the taskbar also reports a monitor update, so act only when a screen really changed.
        $script:screens = Get-Bounds
        Write-Trace 'screens changed'
        & (Join-Path $PSScriptRoot 'skins.ps1'); Start-Process $rm '!RefreshApp'; Wait-Ui 2000; Show-Bars; Set-Layout; & (Join-Path $PSScriptRoot 'taskbar.ps1') | Out-Null }
    $script:barDue = $true
}
# One workspace switch raises several events; the bar is redrawn once for all of them.
$script:barDue = $false
$script:screens = Get-Bounds
Start-Events
$flag = Join-Path $PSScriptRoot 'refresh.flag'
$tick = 0
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(200)
$timer.Add_Tick({
    # A wait inside an event pumps messages, so this tick can arrive while the last one is still working.
    if ($script:busy) { return }
    $script:busy = $true
    try {
    while ($script:line.IsCompleted) {
        $text = $script:line.Result
        if ($null -eq $text) { break }
        Receive-Event $text
        $script:line = $script:sub.StandardOutput.ReadLineAsync()
    }
    if ($script:barDue) { $script:barDue = $false; if (-not $script:gaming -and -not $script:ending) { Update-Bar } }
    # While the Hub records a shortcut the launcher gives up its key. A Hub that died cannot ask for it back.
    $recorder = Join-Path $PSScriptRoot 'recording.flag'
    if (Test-Path $recorder) {
        $owner = [int](Get-Content $recorder -ErrorAction SilentlyContinue)
        if (-not (Get-Process -Id $owner -ErrorAction SilentlyContinue)) {
            Remove-Item $recorder; $null = & $cli command wm-disable-binding-mode --name record
        } elseif (-not $script:released) {
            foreach ($id in 1..4) { $null = [Nexus.Key]::UnregisterHotKey($handle, $id) }
            $script:released = $true
        }
    } elseif ($script:released) { Register-LauncherKeys; $script:released = $false }
    Read-Signal
    # Saved in the Hub: picked up at once, not at the next 2 s round.
    $changed = Join-Path $PSScriptRoot 'settings.flag'
    if (Test-Path $changed) { Remove-Item $changed; Update-Settings; Update-Bar }
    $forget = Join-Path $PSScriptRoot 'clip.flag'
    if (Test-Path $forget) { Remove-Item $forget; Clear-Clips }
    if (++$script:tick % 10) { return }
    Close-HubJob
    Remove-OldClips
    # Every 10 s; written only when something moved.
    if ($script:tick % 50 -eq 0 -and -not $script:gaming -and -not $script:ending) { Save-Positions }
    # The background icon scan finished: fill in the dock, and give back what starting up used.
    if ($scan -and $scan.HasExited) { $script:scan = $null; Read-Index; if (-not $script:gaming) { Update-Bar }; [GC]::Collect() }
    if (($script:sub.HasExited -or $script:tick % 20 -eq 0) -and -not (Test-Wm)) { Write-Trace 'glazewm gone'; [Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown(); return }
    # A Rainmeter that stopped takes the bar and dock with it; do not wait for a window event to bring it back.
    if (-not $script:gaming -and -not $script:ending -and [Nexus.Rain]::FindWindow('DummyRainWClass', $null) -eq [IntPtr]::Zero -and -not (Get-Process Rainmeter -ErrorAction SilentlyContinue) -and (Test-Wm)) { Start-Interface; Update-Bar }
    if ($script:sub.HasExited) { Start-Events }
    # The Hub asks for a redraw after it reloads the skins.
    if (Test-Path $flag) { Remove-Item $flag; Register-LauncherKeys; if (-not $script:gaming) { Show-Bars; Update-Bar } }
    if ($script:themeDue -and -not $script:gaming) { $script:themeDue = $false; Update-AutoTheme }
    } finally { $script:busy = $false }
})
$timer.Start()
Update-AutoTheme
# Only loaded for the first start.
if (-not $script:settings.setup) { . (Join-Path $PSScriptRoot 'wizard.ps1'); Show-Wizard }
[Windows.Threading.Dispatcher]::Run()
Write-Trace 'closing'
if (-not $sub.HasExited) { $sub.Kill() }
# An open Hub runs on this process's second thread and would keep it, and the guard lock, alive.
if ($script:hub) {
    $window = [Nexus.Rain]::FindWindow($null, 'Nexus Hub')
    if ($window -ne [IntPtr]::Zero) { $null = [Nexus.Key]::PostMessage($window, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
    if (-not $script:hub.run.AsyncWaitHandle.WaitOne(3000)) {
        # It will not close: finish the desktop repair here, then end the process.
        $null = & (Join-Path $PSScriptRoot 'recover.ps1')
        [Environment]::Exit(0)
    }
    Close-HubJob
}
