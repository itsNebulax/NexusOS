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
$apps = Get-StartApps | Sort-Object Name | ForEach-Object {
    $id = $_.AppID.ToLower() -replace '[^a-z0-9]', ''
    $name = $_.Name.ToLower() -replace '[^a-z0-9]', ''
    [pscustomobject]@{ name = $_.Name; id = $_.AppID; icon = $(if ($map[$id]) { $map[$id] } else { $map[$name] }) }
}
$json = ConvertTo-Json -Compress -InputObject @{ apps = @($apps); icons = $map }
[IO.File]::WriteAllText((Join-Path $data 'apps.json'), $json)
"apps=$(@($apps).Count) withIcon=$(@($apps | Where-Object icon).Count)"
