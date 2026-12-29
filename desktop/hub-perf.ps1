# The performance page. Sampling runs on its own thread, only while the page is open. Dot-sourced by hub.ps1.
$script:sampler = $null
$data = [hashtable]::Synchronized(@{ stop = $false; cpu = @(); memory = @(); disk = @(); network = @(); table = ''; note = 'Reading...' })

$work = {
    param($data, $hubId)
    function Counter($category, $name, $instance) { try { $c = New-Object Diagnostics.PerformanceCounter($category, $name, $instance); $null = $c.NextValue(); $c } catch { } }
    # Figures Windows hands over at once; performance counters take seconds to start, so the disk one comes later.
    Add-Type -AssemblyName Microsoft.VisualBasic
    Add-Type -Name Times -Namespace Nexus -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool GetSystemTimes(out long idle, out long kernel, out long user);'
    $pc = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
    $totalMb = $pc.TotalPhysicalMemory / 1MB
    $times = $null; $disk = $null
    # The Hub opened from the desktop runs inside the guard itself.
    $guard = if ([Environment]::CommandLine -match 'guard\.ps1') { @($hubId) } else { @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object CommandLine -match 'guard\.ps1' | ForEach-Object { [int]$_.ProcessId }) }
    $cores = [Environment]::ProcessorCount
    $last = @{}; $when = Get-Date; $bytes = $null; $tick = 0
    function Push($key, $value) { $data[$key] = @(@($data[$key]) + [double]$value | Select-Object -Last 60) }
    while (-not $data.stop) {
        Start-Sleep -Milliseconds $(if ($tick) { 1000 } else { 200 })
        $used = $totalMb - $pc.AvailablePhysicalMemory / 1MB
        $now = 0; foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) { if ($n.OperationalStatus -eq 'Up' -and $n.NetworkInterfaceType -ne 'Loopback') { $s = $n.GetIPv4Statistics(); $now += $s.BytesReceived + $s.BytesSent } }
        if ($null -ne $bytes) { Push 'network' ([Math]::Max(0.0, [double]($now - $bytes)) / 1KB) }
        $bytes = $now
        $idle = [long]0; $kernel = [long]0; $user = [long]0
        $null = [Nexus.Times]::GetSystemTimes([ref]$idle, [ref]$kernel, [ref]$user)
        if ($times -and $kernel + $user -gt $times[1]) { Push 'cpu' (100 * (1 - ($idle - $times[0]) / ($kernel + $user - $times[1]))) }
        $times = $idle, ($kernel + $user)
        if ($disk) { Push 'disk' ([Math]::Min(100.0, [double]$disk.NextValue())) } elseif ($tick -ge 2) { $disk = Counter 'PhysicalDisk' '% Disk Time' '_Total' }
        Push 'memory' (100 * $used / $totalMb)
        $data.note = 'RAM in use: {0:N1} of {1:N1} GB' -f ($used / 1KB), ($totalMb / 1KB)
        if ($tick++ % 2) { continue }
        $time = Get-Date; $seen = @{}
        $rows = foreach ($p in Get-Process) {
            $share = 0
            try { $t = $p.TotalProcessorTime.TotalSeconds } catch { $t = $null }
            if ($null -ne $t) { $seen[$p.Id] = $t; if ($last.ContainsKey($p.Id)) { $share = 100 * ($t - $last[$p.Id]) / ($time - $when).TotalSeconds / $cores } }
            $part = if ($p.Id -eq $hubId -and $guard -contains $p.Id) { 'NexusOS guard + this Hub' } elseif ($p.Id -eq $hubId) { 'Nexus Hub (this window)' } elseif ($guard -contains $p.Id) { 'NexusOS guard' } elseif ($p.ProcessName -in 'glazewm', 'glazewm-watcher', 'Rainmeter') { $p.ProcessName }
            [pscustomobject]@{ name = $p.ProcessName; part = $part; mb = $p.PrivateMemorySize64 / 1MB; cpu = [Math]::Max(0.0, [double]$share) }
        }
        $last = $seen; $when = $time
        $line = { param($n, $m, $c) '{0,-28} {1,8:N0} MB {2,6:N1} %' -f $n, $m, $c }
        $text = @('NexusOS (private bytes)', '')
        $text += $rows | Where-Object part | Group-Object part | ForEach-Object { & $line $_.Name ($_.Group | Measure-Object mb -Sum).Sum ($_.Group | Measure-Object cpu -Sum).Sum }
        $text += '', 'Biggest programs on this PC', ''
        $text += $rows | Group-Object name | ForEach-Object { [pscustomobject]@{ n = $_.Name; m = ($_.Group | Measure-Object mb -Sum).Sum; c = ($_.Group | Measure-Object cpu -Sum).Sum } } |
            Sort-Object m -Descending | Select-Object -First 8 | ForEach-Object { & $line $_.n $_.m $_.c }
        $data.table = $text -join [Environment]::NewLine
    }
}

$charts = @{}
foreach ($spec in @(@('cpu', 'CPU', '%', 100), @('memory', 'Memory', '%', 100), @('disk', 'Disk activity', '%', 100), @('network', 'Network', 'KB/s', 0))) {
    $title = New-Object Windows.Controls.TextBlock -Property @{ Text = $spec[1]; FontWeight = 'SemiBold'; Margin = '0,0,0,6' }
    $canvas = New-Object Windows.Controls.Canvas -Property @{ Width = 300; Height = 90; ClipToBounds = $true }
    foreach ($y in 22, 45, 67) { $null = $canvas.Children.Add((New-Object Windows.Shapes.Line -Property @{ X2 = 300; Y1 = $y; Y2 = $y; Stroke = $res['Line'] })) }
    $area = New-Object Windows.Shapes.Polygon -Property @{ Opacity = 0.22 }
    $path = New-Object Windows.Shapes.Polyline -Property @{ StrokeThickness = 1.5 }
    $null = $canvas.Children.Add($area); $null = $canvas.Children.Add($path)
    $stack = New-Object Windows.Controls.StackPanel
    # Scale labels over the plot, and the times of its two ends under it.
    $scale = foreach ($y in 0, 38, 76) { $label = New-Object Windows.Controls.TextBlock -Property @{ FontSize = 9; Opacity = 0.55 }; [Windows.Controls.Canvas]::SetLeft($label, 2); [Windows.Controls.Canvas]::SetTop($label, $y); $null = $canvas.Children.Add($label); $label }
    $times = New-Object Windows.Controls.DockPanel -Property @{ Margin = '0,3,0,0'; LastChildFill = $false }
    $first = New-Object Windows.Controls.TextBlock -Property @{ FontSize = 10; Opacity = 0.55 }
    $last = New-Object Windows.Controls.TextBlock -Property @{ FontSize = 10; Opacity = 0.55 }
    [Windows.Controls.DockPanel]::SetDock($last, 'Right'); $null = $times.Children.Add($first); $null = $times.Children.Add($last)
    $null = $stack.Children.Add($title); $null = $stack.Children.Add((New-Object Windows.Controls.Viewbox -Property @{ Child = $canvas; Stretch = 'Uniform' })); $null = $stack.Children.Add($times)
    $card = New-Object Windows.Controls.Border -Property @{ CornerRadius = 12; Padding = '12'; Margin = '0,0,10,10'; Child = $stack }
    $card.Background = $res['Card']
    $null = $ui.graphs.Children.Add($card)
    $charts[$spec[0]] = @{ title = $title; name = $spec[1]; unit = $spec[2]; max = $spec[3]; area = $area; path = $path; scale = $scale; first = $first; last = $last }
}
function Show-Perf {
    $ui.total.Text = $data.note
    $ui.perf.Text = $data.table
    foreach ($key in $charts.Keys) {
        $c = $charts[$key]; $values = @($data[$key])
        if (-not $values.Count) { continue }
        $max = if ($c.max) { $c.max } else { [Math]::Max(10.0, [double]($values | Measure-Object -Maximum).Maximum) }
        $line = New-Object Windows.Media.PointCollection
        $x = 300 - ($values.Count - 1) * (300 / 59)
        $start = $x
        foreach ($v in $values) { $line.Add((New-Object Windows.Point($x, (88 - 84 * [Math]::Min(1.0, [double]$v / $max))))); $x += 300 / 59 }
        $fill = New-Object Windows.Media.PointCollection (, [Windows.Point[]]@($line))
        $fill.Add((New-Object Windows.Point(300, 90))); $fill.Add((New-Object Windows.Point($start, 90)))
        $c.path.Points = $line; $c.path.Stroke = $res['Accent']
        $c.area.Points = $fill; $c.area.Fill = $res['Accent']
        $c.title.Text = '{0}   {1:N0} {2}' -f $c.name, $values[-1], $c.unit
        $i = 0; foreach ($label in $c.scale) { $label.Text = '{0:N0} {1}' -f ($max * (1.0 - $i * 0.5)), $c.unit; $i++ }
        $c.first.Text = (Get-Date).AddSeconds(-($values.Count - 1)).ToString('HH:mm:ss')
        $c.last.Text = (Get-Date).ToString('HH:mm:ss')
    }
}
$perfTimer = New-Object Windows.Threading.DispatcherTimer
$perfTimer.Interval = [TimeSpan]::FromSeconds(1)
$perfTimer.Add_Tick({ Show-Perf })
function Start-Perf {
    if ($script:sampler) { return }
    $data.stop = $false
    $script:sampler = [PowerShell]::Create().AddScript($work.ToString()).AddArgument($data).AddArgument($PID)
    $null = $script:sampler.BeginInvoke()
    $perfTimer.Start()
}
function Stop-Perf {
    if (-not $script:sampler) { return }
    $perfTimer.Stop()
    $data.stop = $true
    $null = $script:sampler.BeginStop($null, $null)
    $script:sampler = $null
}
