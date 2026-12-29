# Lists Start menu apps and saves their icons for the dock and launcher.
Add-Type -AssemblyName System.Drawing
$data = Join-Path $PSScriptRoot 'zebar\nexus\data'
$icons = Join-Path $data 'icons'
$null = New-Item -ItemType Directory -Force $icons
$map = @{}
function Save-Icon($exe, $key) {
    $key = $key.ToLower() -replace '[^a-z0-9]', ''
    if (-not $key -or $map.ContainsKey($key) -or -not $exe -or -not (Test-Path -LiteralPath $exe)) { return }
    $target = Join-Path $icons "$key.png"
    try {
        $bmp = [System.Drawing.Icon]::ExtractAssociatedIcon($exe).ToBitmap()
        $bmp.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
    } catch { }
    # A picture that is on screen cannot be overwritten; the one already there is still good.
    if (Test-Path -LiteralPath $target) { $map[$key] = "data/icons/$key.png" }
}
# Running programs, keyed by process name.
Get-Process | Where-Object MainWindowTitle | ForEach-Object { Save-Icon $_.Path $_.ProcessName }
# Start menu shortcuts, keyed by app name and by program name.
$shell = New-Object -ComObject WScript.Shell
Get-ChildItem "$env:ProgramData\Microsoft\Windows\Start Menu", "$env:APPDATA\Microsoft\Windows\Start Menu" -Recurse -Filter *.lnk | ForEach-Object {
    $target = $shell.CreateShortcut($_.FullName).TargetPath
    if ($target -like '*.exe') { Save-Icon $target $_.BaseName; Save-Icon $target ([IO.Path]::GetFileNameWithoutExtension($target)) }
}
# Store apps keep their logo as a picture inside the package.
foreach ($pkg in Get-AppxPackage) {
    try {
        foreach ($app in (Get-AppxPackageManifest $pkg).Package.Applications.Application) {
            $logo = $app.VisualElements.Square44x44Logo
            if (-not $logo) { continue }
            $base = Join-Path $pkg.InstallLocation $logo
            $file = Get-ChildItem ($base -replace '\.png$', '*.png') -ErrorAction SilentlyContinue |
                Sort-Object { $_.Name -notmatch 'targetsize-(32|48)_altform-unplated' }, { $_.Name -match 'contrast' } | Select-Object -First 1
            $key = "$($pkg.PackageFamilyName)!$($app.Id)".ToLower() -replace '[^a-z0-9]', ''
            $target = Join-Path $icons "$key.png"
            if ($file) { try { Copy-Item -LiteralPath $file.FullName $target -Force } catch { } }
            if (Test-Path -LiteralPath $target) { $map[$key] = "data/icons/$key.png" }
        }
    } catch { }
}
# Whatever is still without one gets the picture Windows itself shows for it in the Start menu.
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
namespace Nexus {
    public static class ShellIcon {
        [StructLayout(LayoutKind.Sequential)] public struct Size { public int Width, Height; }
        [StructLayout(LayoutKind.Sequential)] struct Info { public int Type, Width, Height, Stride; public ushort Planes, Depth; public IntPtr Bits; }
        [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IFactory { [PreserveSig] int GetImage(Size size, int flags, out IntPtr bitmap); }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHCreateItemFromParsingName(string name, IntPtr context, ref Guid type, out IFactory item);
        [DllImport("gdi32.dll")] static extern int GetObject(IntPtr handle, int size, out Info info);
        [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr handle);
        public static bool Save(string name, string file) {
            IFactory item; IntPtr handle; Info info; Guid type = typeof(IFactory).GUID;
            if (SHCreateItemFromParsingName(name, IntPtr.Zero, ref type, out item) != 0) return false;
            Size size; size.Width = 32; size.Height = 32;
            // The icon only, never a preview.
            if (item.GetImage(size, 4, out handle) != 0) return false;
            try {
                if (GetObject(handle, Marshal.SizeOf(typeof(Info)), out info) == 0 || info.Depth != 32) return false;
                // The pixels keep their transparency only when read directly.
                using (var view = new Bitmap(info.Width, info.Height, info.Stride, PixelFormat.Format32bppPArgb, info.Bits))
                using (var copy = new Bitmap(view)) copy.Save(file, ImageFormat.Png);
                return true;
            } finally { DeleteObject(handle); }
        }
    }
}
'@
$apps = Get-StartApps | Sort-Object Name | ForEach-Object {
    $id = $_.AppID.ToLower() -replace '[^a-z0-9]', ''
    $name = $_.Name.ToLower() -replace '[^a-z0-9]', ''
    if (-not $map[$id] -and -not $map[$name]) {
        $target = Join-Path $icons "$id.png"
        try { if ($id -and [Nexus.ShellIcon]::Save("shell:AppsFolder\$($_.AppID)", $target)) { $map[$id] = "data/icons/$id.png" } } catch { }
    }
    [pscustomobject]@{ name = $_.Name; id = $_.AppID; icon = $(if ($map[$id]) { $map[$id] } else { $map[$name] }) }
}
$json = ConvertTo-Json -Compress -InputObject @{ apps = @($apps); icons = $map }
[IO.File]::WriteAllText((Join-Path $data 'apps.json'), $json)
"apps=$(@($apps).Count) withIcon=$(@($apps | Where-Object icon).Count)"
