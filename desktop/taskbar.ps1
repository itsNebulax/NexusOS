# Hides the Windows taskbar while the NexusOS dock is up. "-Show" puts it back exactly as before.
param([switch]$Show)
Add-Type -Name Bar -Namespace Nexus -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct Data { public int Size; public System.IntPtr Window; public uint Message; public uint Edge; public int L, T, R, B; public System.IntPtr Param; }
[DllImport("shell32.dll")] public static extern System.IntPtr SHAppBarMessage(uint message, ref Data data);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern System.IntPtr FindWindowEx(System.IntPtr parent, System.IntPtr after, string cls, string title);
[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr h, int cmd);
'@
$saved = Join-Path $PSScriptRoot 'original-taskbar.txt'
if ($Show -and -not (Test-Path $saved)) { return }
$data = New-Object Nexus.Bar+Data
$data.Size = [Runtime.InteropServices.Marshal]::SizeOf($data)
$data.Window = [Nexus.Bar]::FindWindowEx([IntPtr]::Zero, [IntPtr]::Zero, 'Shell_TrayWnd', $null)
# Auto-hide frees the screen space the taskbar reserves.
if ($Show) { $state = [int](Get-Content $saved) }
else {
    if (-not (Test-Path $saved)) { Set-Content $saved ([int][Nexus.Bar]::SHAppBarMessage(4, [ref]$data)) }
    $state = 1
}
$data.Param = [IntPtr]$state
$null = [Nexus.Bar]::SHAppBarMessage(10, [ref]$data)
$cmd = if ($Show) { 5 } else { 0 }
# Explorer shows the bar again while it applies the new state, so wait for that first.
if (-not $Show) { Start-Sleep -Milliseconds 800 }
$null = [Nexus.Bar]::ShowWindow($data.Window, $cmd)
# Extra monitors have their own taskbar window.
$other = [IntPtr]::Zero
while (($other = [Nexus.Bar]::FindWindowEx([IntPtr]::Zero, $other, 'Shell_SecondaryTrayWnd', $null)) -ne [IntPtr]::Zero) { $null = [Nexus.Bar]::ShowWindow($other, $cmd) }
if ($Show) { Remove-Item $saved -ErrorAction SilentlyContinue; 'taskbar restored' } else { 'taskbar hidden' }
