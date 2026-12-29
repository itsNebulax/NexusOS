# The NexusOS widget format (the plugin SDK). A widget is data only, so importing one cannot run code.
$root = Join-Path $PSScriptRoot '..'
$store = Join-Path $root 'widgets'
$skins = Join-Path $root 'rainmeter\Skins\NexusOS'
$types = 'text', 'clock', 'cpu', 'memory', 'network', 'shortcut'
$formats = @{ 'time' = '%H:%M'; 'seconds' = '%H:%M:%S'; 'date' = '%A, %#d %B'; 'week' = 'Week %V' }

# Returns a clean copy of an untrusted widget, or throws.
function Test-NexusWidget($w, $appIds) {
    $name = [string]$w.name; $type = [string]$w.type
    if ($name -notmatch '^[A-Za-z0-9 ]{1,24}$' -or $name.Trim() -match '^(con|prn|aux|nul|com\d|lpt\d)$') { throw 'Name: 1-24 letters, digits or spaces.' }
    if ($types -notcontains $type) { throw "Type must be one of: $($types -join ', ')." }
    $clean = [ordered]@{ nexusWidget = 1; name = $name.Trim(); type = $type }
    if (-not $clean.name) { throw 'Name is empty.' }
    if ($type -eq 'text') {
        # Characters Rainmeter would read as variables, sections or commands are removed.
        $clean.text = (([string]$w.text) -replace '[\[\]#%"''\r\n]', ' ').Trim()
        if ($clean.text.Length -gt 120) { throw 'Text: 120 characters at most.' }
    }
    if ($type -eq 'clock') {
        if (-not $formats.ContainsKey([string]$w.format)) { throw "Clock format must be one of: $($formats.Keys -join ', ')." }
        $clean.format = [string]$w.format
    }
    if ($type -eq 'shortcut') {
        if ($appIds -notcontains [string]$w.target -or ([string]$w.target) -match '["\[\]#]') { throw 'Shortcut target must be an app installed on this PC.' }
        $clean.target = [string]$w.target
    }
    [pscustomobject]$clean
}

function Get-NexusSkinName($name) { 'Custom-' + ($name -replace ' ', '_') }

function Save-NexusWidget($w) {
    $null = New-Item -ItemType Directory -Force $store
    ConvertTo-Json $w | Set-Content (Join-Path $store "$($w.name).json") -Encoding UTF8
    $skin = Join-Path $skins (Get-NexusSkinName $w.name)
    $null = New-Item -ItemType Directory -Force $skin
    $body = switch ($w.type) {
        'text' { "[Value]`nMeter=String`nMeterStyle=T`nText=$($w.text)`nX=12`nY=30`nW=152`nH=36`nClipString=1" }
        'clock' { "[m]`nMeasure=Time`nFormat=$($formats[$w.format])`n[Value]`nMeter=String`nMeterStyle=T`nMeasureName=m`nFontSize=16`nFontColor=#Accent#`nX=12`nY=30" }
        'cpu' { "[m]`nMeasure=CPU`n[Value]`nMeter=String`nMeterStyle=T`nMeasureName=m`nText=%1%`nFontSize=18`nFontColor=#Accent#`nX=12`nY=30" }
        'memory' { "[used]`nMeasure=PhysicalMemory`n[Value]`nMeter=String`nMeterStyle=T`nMeasureName=used`nAutoScale=1`nNumOfDecimals=1`nText=%1B`nFontSize=16`nFontColor=#Accent#`nX=12`nY=30" }
        'network' { "[down]`nMeasure=NetIn`n[up]`nMeasure=NetOut`n[Value]`nMeter=String`nMeterStyle=T`nMeasureName=down`nMeasureName2=up`nAutoScale=1`nText=Down %1B/s   Up %2B/s`nX=12`nY=34" }
        'shortcut' { "[Value]`nMeter=String`nMeterStyle=T`nText=Open`nFontSize=14`nFontColor=#Accent#`nSolidColor=0,0,0,1`nX=12`nY=30`nLeftMouseUpAction=[`"explorer.exe`" `"shell:AppsFolder\$($w.target)`"]" }
    }
    @"
[Rainmeter]
Group=NexusOS | Widgets
Update=2000
AccurateText=1
DynamicWindowSize=1
ContextTitle=Hide this widget
ContextAction=[!DeactivateConfig]

[Variables]
@include=#@#theme.inc

[T]
FontFace=#Font#
FontSize=9
FontColor=#Text#
AntiAlias=1
DynamicVariables=1

[Panel]
Meter=Shape
Shape=Rectangle 0.5,0.5,175,71,12 | Fill Color #Bg# | StrokeWidth 1 | Stroke Color #Line#
DynamicVariables=1

[Title]
Meter=String
MeterStyle=T
Text=$($w.name)
FontColor=#Dim#
X=12
Y=8

$($body -replace "`n", "`r`n")
"@ | Set-Content (Join-Path $skin 'widget.ini') -Encoding Unicode
    if (Get-Command Set-FileScale -ErrorAction SilentlyContinue) { Set-FileScale (Join-Path $skin 'widget.ini') "NexusOS\$(Get-NexusSkinName $w.name)" }
}

function Remove-NexusWidget($name) {
    if ($name -notmatch '^[A-Za-z0-9 ]{1,24}$') { return }
    Remove-Item (Join-Path $store "$name.json") -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $skins (Get-NexusSkinName $name)) -Recurse -ErrorAction SilentlyContinue
}
