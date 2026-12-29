# Gives back the title bars GlazeWM hid and the wallpaper NexusOS replaced. Safe to run at any time.
param([switch]$TitlesOnly)
Add-Type -Name Win -Namespace Nexus -MemberDefinition @'
public delegate bool EnumProc(System.IntPtr h, System.IntPtr p);
[DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, System.IntPtr p);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h);
[DllImport("user32.dll")] public static extern int GetWindowLong(System.IntPtr h, int i);
[DllImport("user32.dll")] public static extern int SetWindowLong(System.IntPtr h, int i, int v);
[DllImport("user32.dll")] public static extern bool SetWindowPos(System.IntPtr h, System.IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfo(uint action, uint param, string value, uint flags);
'@
$count = 0
$fix = [Nexus.Win+EnumProc] {
    param($h, $p)
    $style = [Nexus.Win]::GetWindowLong($h, -16)
    # GlazeWM removes only WS_DLGFRAME, so a window with WS_BORDER alone had a title bar.
    if ([Nexus.Win]::IsWindowVisible($h) -and ($style -band 0x00800000) -and -not ($style -band 0x00400000)) {
        $null = [Nexus.Win]::SetWindowLong($h, -16, $style -bor 0x00400000)
        $null = [Nexus.Win]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, 0, 0, 0x37)
        $script:count++
    }
    $true
}
# Only when borderless was on; otherwise thin-bordered windows would gain a title bar they never had.
$hid = 'glazewm.yaml', 'glazewm.lite.yaml' | Where-Object { $p = Join-Path $PSScriptRoot $_; (Test-Path $p) -and [IO.File]::ReadAllText($p) -match 'hide_title_bar:\s*enabled: true' }
if ($hid) { $null = [Nexus.Win]::EnumWindows($fix, [IntPtr]::Zero) }
"title bars restored: $count"

if (-not $TitlesOnly) { & (Join-Path $PSScriptRoot 'taskbar.ps1') -Show }

$saved = Join-Path $PSScriptRoot 'original-wallpaper.txt'
if (-not $TitlesOnly -and (Test-Path $saved)) {
    # An empty file means there was no wallpaper picture before. A file that cannot be read (another copy of this
    # script just removed it) means nothing is known, and nothing must change.
    try { $picture = [IO.File]::ReadAllText($saved).Trim() } catch { $picture = $null }
    if ($null -ne $picture -and [Nexus.Win]::SystemParametersInfo(20, 0, $picture, 3)) { Remove-Item $saved -ErrorAction SilentlyContinue; 'wallpaper restored' }
}
