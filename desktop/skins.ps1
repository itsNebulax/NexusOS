# Writes the balanced-mode Rainmeter skins. Edit the colors in Skins\NexusOS\@Resources\theme.inc afterwards.
$rm = Join-Path $PSScriptRoot '..\rainmeter'
$skins = Join-Path $rm 'Skins\NexusOS'
# Rainmeter needs UTF-16 for icon characters.
function Save($path, $text) { $null = New-Item -ItemType Directory -Force (Split-Path $path); $text | Set-Content $path -Encoding Unicode }
function I($code) { [string][char]$code }
. (Join-Path $PSScriptRoot 'core.ps1')
$settings = Get-NexusSettings

if (-not (Test-Path "$skins\@Resources\theme.inc")) {
    Save "$skins\@Resources\theme.inc" @'
[Variables]
Bg=13,12,19,225
Line=167,139,250,70
Accent=167,139,250,255
Text=236,234,244,255
Dim=147,143,168,255
Font=Segoe UI
Icons=Segoe Fluent Icons
'@
}
# The bar and dock highlights follow the accent; themes written before this had no plain RGB value.
$inc = "$skins\@Resources\theme.inc"
if (-not (Select-String -Path $inc -Pattern '^AccentRgb=' -Quiet)) {
    $rgb = [regex]::Match((Get-Content $inc -Raw), '(?m)^Accent=(\d+,\d+,\d+)').Groups[1].Value
    if ($rgb) { Add-Content $inc "AccentRgb=$rgb" -Encoding Unicode }
}
$headText = @'
[Rainmeter]
Update=2000
AccurateText=1
DynamicWindowSize=1

[Metadata]
Name=NexusOS

[Variables]
@include=#@#theme.inc
Cli=C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe
__VARS__

[T]
FontFace=#Font#
FontSize=9
FontColor=#Text#
AntiAlias=1
DynamicVariables=1
'@
# Right-click menu, the same on the bar and on every widget.
$themes = [ordered]@{ Violet = '167,139,250'; Ice = '96,200,250'; Rose = '250,120,170'; Mint = '110,245,200' }
$menu = @()
foreach ($t in $themes.GetEnumerator()) {
    $c = $t.Value
    $menu += ,@("$($t.Key) theme", "[!WriteKeyValue Variables Accent $c,255 `"#@#theme.inc`"][!WriteKeyValue Variables Line $c,70 `"#@#theme.inc`"][!WriteKeyValue Variables AccentRgb $c `"#@#theme.inc`"][!SetVariableGroup AccentRgb $c NexusOS][!SetVariableGroup Accent $c,255 NexusOS][!SetVariableGroup Line $c,70 NexusOS][!UpdateMeterGroup * NexusOS][!RedrawGroup NexusOS]")
}
$menu += ,@('Faded widgets', '[!SetTransparencyGroup 170 Widgets]')
$menu += ,@('Solid widgets', '[!SetTransparencyGroup 255 Widgets]')
$menu += ,@('Show all widgets', '[!ActivateConfig NexusOS\Clock Clock.ini][!ActivateConfig NexusOS\System System.ini][!ActivateConfig NexusOS\Volume Volume.ini]')
function Head($vars = '', $group = 'NexusOS', [switch]$Widget) {
    $lines = @("[Rainmeter]", "Group=$group")
    $items = @($menu); if ($Widget) { $items += ,@('Hide this widget', '[!DeactivateConfig]') }
    $n = 1
    foreach ($item in $items) { $suffix = $(if ($n -gt 1) { $n }); $lines += "ContextTitle$suffix=$($item[0])"; $lines += "ContextAction$suffix=$($item[1])"; $n++ }
    $headText.Replace('__VARS__', $vars).Replace('[Rainmeter]', ($lines -join "`n"))
}
$head = Head
$widgetHead = Head '' 'NexusOS | Widgets' -Widget
function Panel($w, $h, $r = 12) { @"
[Panel]
Meter=Shape
Shape=Rectangle 0.5,0.5,($w-1),($h-1),$r | Fill Color #Bg# | StrokeWidth 1 | Stroke Color #Line#
DynamicVariables=1
"@ }
function Run($name, $program, $parameter) { @"
[$name]
Measure=Plugin
Plugin=RunCommand
Program="$program"
Parameter=$parameter
State=Hide
"@ }

if (-not (Test-Path "$skins\@Resources\signal.inc")) { Save "$skins\@Resources\signal.inc" "[Variables]`r`nSignal=" }

# ---- top bar
# Plain click actions, not RunCommand: Rainmeter ends RunCommand children when skins reload or it quits.
# Rainmeter passes these unquoted, so a folder with spaces needs its short 8.3 name.
$here = $PSScriptRoot
if ($here -match ' ') { $here = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($here).ShortPath }
function Script($name, $extra = '') { "[`"conhost.exe`" --headless powershell.exe -NoProfile -ExecutionPolicy RemoteSigned $extra -File $(Join-Path $here $name)]" }
$bar = @((Head "W=(#SCREENAREAWIDTH#-16)`nActive=1"), (Panel '#W#' 30 10))
$x = 72
foreach ($n in 1..4) {
    $space = $settings.workspaces."$n"
    $glyph = if ($space.icon) { I $workspaceIcons[$space.icon] }
    $label = if ($space.name) { $space.name } elseif (-not $glyph) { "$n" }
    $width = [Math]::Max(24, [int]$(if ($glyph) { 20 } else { 0 }) + [int]$(if ($label -and $space.name) { $label.Length * 7 + 8 } else { 0 }) + $(if ($glyph -and $label) { 4 } else { 0 }))
    $bar += Run "Go$n" '#Cli#' "command focus --workspace $n"
    $bar += @"
[Box$n]
Meter=Shape
Shape=Rectangle 0,0,$width,22,7 | Fill Color #AccentRgb#,(#Active#=$n ? 110 : 1) | StrokeWidth 0
X=$x
Y=4
DynamicVariables=1
LeftMouseUpAction=[!CommandMeasure Go$n Run]
ToolTipText=Workspace $n
"@
    if ($glyph) { $bar += "[Icon$n]`r`nMeter=String`r`nMeterStyle=T`r`nFontFace=#Icons#`r`nText=$glyph`r`nStringAlign=CenterCenter`r`nX=$($x + $(if ($label) { 13 } else { $width / 2 }))`r`nY=15" }
    if ($label) { $bar += "[Num$n]`r`nMeter=String`r`nMeterStyle=T`r`nText=$label`r`nStringAlign=CenterCenter`r`nX=$($x + $(if ($glyph) { 11 + $width / 2 } else { $width / 2 }))`r`nY=15" }
    $x += $width + 4
}
$bar += @'
[Brand]
Meter=String
MeterStyle=T
Text=NexusOS
StringStyle=Bold
StringAlign=LeftCenter
X=12
Y=15
ToolTipText=All apps
LeftMouseUpAction=["explorer.exe" "shell:AppsFolder"]

[mCpu]
Measure=CPU
[mRam]
Measure=PhysicalMemory
[mTotal]
Measure=PhysicalMemory
Total=1
[mRamPct]
Measure=Calc
Formula=mRam / mTotal * 100
[mBat]
Measure=Plugin
Plugin=PowerPlugin
PowerState=PERCENT
[mTime]
Measure=Time
Format=%a %#d %b   %H:%M

[Stats]
Meter=String
MeterStyle=T
MeasureName=mCpu
MeasureName2=mRamPct
MeasureName3=mBat
Text=CPU %1%    RAM %2%    Bat %3%
NumOfDecimals=0
FontColor=#Dim#
StringAlign=RightCenter
X=(#W#-192)
Y=15
[Clock]
Meter=String
MeterStyle=T
MeasureName=mTime
StringAlign=RightCenter
X=(#W#-92)
Y=15
'@
$bar += @"
[QuickButton]
Meter=String
MeterStyle=T
FontFace=#Icons#
Text=$(I 0xE9E9)
StringAlign=CenterCenter
X=(#W#-70)
Y=15
SolidColor=0,0,0,1
ToolTipText=Quick settings
LeftMouseUpAction=[!WriteKeyValue Variables Signal quick "#@#signal.inc"]
"@
$bar += @"
[HubButton]
Meter=String
MeterStyle=T
FontFace=#Icons#
Text=$(I 0xE713)
StringAlign=CenterCenter
X=(#W#-44)
Y=15
SolidColor=0,0,0,1
ToolTipText=Nexus Hub
LeftMouseUpAction=[!WriteKeyValue Variables Signal hub "#@#signal.inc"]
"@
$bar += @"
[Power]
Meter=String
MeterStyle=T
FontFace=#Icons#
Text=$(I 0xE7E8)
StringAlign=CenterCenter
X=(#W#-18)
Y=15
ToolTipText=Exit NexusOS
LeftMouseUpAction=[!WriteKeyValue Variables Signal stop "#@#signal.inc"]
"@
# If NexusOS stops telling the bar it is alive (it crashed), the bar starts it again, and starting repairs the
# desktop first. Counted in updates of 2 s: about 40 s. Only the first screen's bar does this.
$host32 = "$env:windir\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"
if (-not (Test-Path $host32)) { $host32 = 'powershell.exe' }
$beat = @"
[Beat]
Measure=Calc
Formula=Beat+1
IfCondition=Beat > 20
IfTrueAction=["conhost.exe" --headless $host32 -NoProfile -ExecutionPolicy RemoteSigned -File $(Join-Path $here 'guard.ps1') -Balanced]
"@
Save "$skins\Bar\Bar.ini" ((@($bar) + $beat) -join "`r`n`r`n")
Add-Type -AssemblyName System.Windows.Forms
$extra = @([Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary })
for ($m = 0; $m -lt $extra.Count; $m++) {
    $copy = ($bar -join "`r`n`r`n").Replace('W=(#SCREENAREAWIDTH#-16)', "W=$($extra[$m].Bounds.Width - 16)")
    Save "$skins\Bar$($m + 2)\Bar.ini" $copy
}

# ---- dock: the pins from the settings, then up to nine running windows filled in by balanced.ps1
$pins = @($settings.pins)
$base = 12 + $pins.Count * 44
$slots = (1..9 | ForEach-Object { "Img$_=`nId$_=`nTip$_=`nOn$_=0" }) -join "`n"
$dock = @((Head "Count=0`n$slots"), (Panel "($base+#Count#*44)" 52 16))
$built = @{
    'builtin:apps' = @(0xE71D, 'All apps', '["explorer.exe" "shell:AppsFolder"]')
    'builtin:files' = @(0xE8B7, 'Files', '["explorer.exe"]')
    'builtin:terminal' = $(if (Test-Path 'C:\Program Files\Git\git-bash.exe') { @(0xE756, 'Linux terminal', '["C:\Program Files\Git\git-bash.exe"]') } else { @(0xE756, 'Terminal', '["powershell.exe"]') })
    'builtin:tasks' = @(0xE9D9, 'Task manager', '["taskmgr.exe"]')
}
$appFile = Join-Path $PSScriptRoot 'zebar\nexus\data\apps.json'
$appList = if (Test-Path $appFile) { (Get-Content $appFile -Raw -Encoding UTF8 | ConvertFrom-Json).apps }
for ($i = 0; $i -lt $pins.Count; $i++) {
    $pin = $pins[$i]; $center = 28 + $i * 44
    $menu = "RightMouseUpAction=[!WriteKeyValue Variables Signal `"pin $i`" `"#@#signal.inc`"]"
    if ($pin -is [string]) {
        $b = $built[$pin]
        $dock += "[Pin$i]`r`nMeter=String`r`nMeterStyle=T`r`nFontFace=#Icons#`r`nFontSize=15`r`nText=$(I $b[0])`r`nStringAlign=CenterCenter`r`nSolidColor=0,0,0,1`r`nW=40`r`nH=40`r`nX=$center`r`nY=26`r`nToolTipText=$($b[1])`r`nLeftMouseUpAction=$($b[2])`r`n$menu`r`nMouseOverAction=[!CommandMeasure Pin${i}A `"Stop 2`"][!CommandMeasure Pin${i}A `"Execute 1`"]`r`nMouseLeaveAction=[!CommandMeasure Pin${i}A `"Stop 1`"][!CommandMeasure Pin${i}A `"Execute 2`"]"
        $steps = @(16, 18, 19) | ForEach-Object { "[!SetOption Pin$i FontSize $_][!UpdateMeter Pin$i][!Redraw]" }
        $dock += "[Pin${i}A]`r`nMeasure=Plugin`r`nPlugin=ActionTimer`r`nActionList1=A | Wait 18 | B | Wait 18 | C`r`nActionList2=B | Wait 18 | A | Wait 18 | D`r`nA=$($steps[0])`r`nB=$($steps[1])`r`nC=$($steps[2])`r`nD=[!SetOption Pin$i FontSize 15][!UpdateMeter Pin$i][!Redraw]"
    } else {
        $app = $appList | Where-Object id -eq $pin.id | Select-Object -First 1
        $image = if ($app.icon) { Join-Path (Join-Path $PSScriptRoot 'zebar\nexus') ($app.icon -replace '/', '\') } else { '#@#app.png' }
        $dock += "[Pin$i]`r`nMeter=Image`r`nImageName=$image`r`nX=$($center - 12)`r`nY=14`r`nW=24`r`nH=24`r`nToolTipText=$($pin.name)`r`nLeftMouseUpAction=[`"explorer.exe`" `"shell:AppsFolder\$($pin.id)`"]`r`n$menu"
    }
}
foreach ($n in 1..9) {
    $x = $base + ($n - 1) * 44
    $dock += "DynamicVariables=1"
    $dock += Run "Close$n" '#Cli#' "command --id #Id$n# close"
    $dock += @"
DynamicVariables=1
[Hi$n]
Meter=Shape
Shape=Rectangle 0,0,40,40,10 | Fill Color #AccentRgb#,(#On$n#*90+1) | StrokeWidth 0
X=$x
Y=6
Hidden=1
DynamicVariables=1
LeftMouseUpAction=[!WriteKeyValue Variables Signal "open #Id$n#" "#@#signal.inc"]
RightMouseUpAction=[!WriteKeyValue Variables Signal "dock #Id$n#" "#@#signal.inc"]
ToolTipText=#Tip$n#
MouseOverAction=[!CommandMeasure Grow$n "Stop 2"][!CommandMeasure Grow$n "Execute 1"]
MouseLeaveAction=[!CommandMeasure Grow$n "Stop 1"][!CommandMeasure Grow$n "Execute 2"]
[Icon$n]
Meter=Image
ImageName=#Img$n#
X=$($x + 8)
Y=14
W=24
H=24
Hidden=1
DynamicVariables=1
"@
}
foreach ($n in 1..9) {
    $x = $base + ($n - 1) * 44
    # Icon sizes on the way up, centered in the 40 px box.
    $step = @{}
    foreach ($size in 24, 27, 30, 32) { $o = [int]((40 - $size) / 2); $step[$size] = "[!SetOption Icon$n W $size][!SetOption Icon$n H $size][!SetOption Icon$n X $($x + $o)][!SetOption Icon$n Y $(6 + $o)][!UpdateMeter Icon$n][!Redraw]" }
    $dock += "[Grow$n]`r`nMeasure=Plugin`r`nPlugin=ActionTimer`r`nActionList1=A | Wait 18 | B | Wait 18 | C`r`nActionList2=B | Wait 18 | A | Wait 18 | D`r`nA=$($step[27])`r`nB=$($step[30])`r`nC=$($step[32])`r`nD=$($step[24])"
}
Save "$skins\Dock\Dock.ini" ($dock -join "`r`n`r`n")

# ---- desktop widgets: each is its own skin, so each can be dragged
Save "$skins\Clock\Clock.ini" (@($widgetHead, (Panel 176 82), @'
[mTime]
Measure=Time
Format=%H:%M
[mDate]
Measure=Time
Format=%a, %#d %B
[Time]
Meter=String
MeterStyle=T
MeasureName=mTime
FontFace=Consolas
FontSize=24
FontColor=#Accent#
StringAlign=CenterCenter
X=88
Y=34
[Date]
Meter=String
MeterStyle=T
MeasureName=mDate
FontColor=#Dim#
StringAlign=CenterCenter
X=88
Y=66
'@) -join "`r`n`r`n")

Save "$skins\System\System.ini" (@($widgetHead, (Panel 176 150), @'
[mCpu]
Measure=CPU
[mRam]
Measure=PhysicalMemory
[mIn]
Measure=NetIn
[mOut]
Measure=NetOut
[CpuTitle]
Meter=String
MeterStyle=T
MeasureName=mCpu
Text=CPU  %1%
FontColor=#Dim#
X=12
Y=8
[Graph]
Meter=Line
MeasureName=mCpu
LineColor=#Accent#
DynamicVariables=1
X=12
Y=28
W=152
H=40
[RamTitle]
Meter=String
MeterStyle=T
MeasureName=mRam
AutoScale=1
NumOfDecimals=1
Text=Memory  %1B used
FontColor=#Dim#
X=12
Y=76
[RamBar]
Meter=Bar
MeasureName=mRam
BarOrientation=Horizontal
BarColor=#Accent#
DynamicVariables=1
SolidColor=255,255,255,30
X=12
Y=96
W=152
H=5
[Net]
Meter=String
MeterStyle=T
MeasureName=mIn
MeasureName2=mOut
AutoScale=1
NumOfDecimals=0
Text=Down %1B/s   Up %2B/s
X=12
Y=120
'@) -join "`r`n`r`n")

Save "$skins\Volume\Volume.ini" (@($widgetHead, (Panel 176 54), @"
[mVol]
Measure=Plugin
Plugin=Win7AudioPlugin
[mLevel]
Measure=Calc
Formula=mVol
RegExpSubstitute=1
Substitute="^-1$":"muted","^(\d+)$":"\1%"
[Label]
Meter=String
MeterStyle=T
MeasureName=mLevel
Text=Volume  %1
FontColor=#Dim#
X=12
Y=8
[Down]
Meter=String
MeterStyle=T
FontFace=#Icons#
Text=$(I 0xE949)
X=32
Y=30
SolidColor=0,0,0,1
ToolTipText=Volume down
LeftMouseUpAction=[!CommandMeasure mVol "ChangeVolume -10"]
[Mute]
Meter=String
MeterStyle=T
FontFace=#Icons#
Text=$(I 0xE74F)
X=80
Y=30
SolidColor=0,0,0,1
ToolTipText=Mute
LeftMouseUpAction=[!CommandMeasure mVol "ToggleMute"]
[Up]
Meter=String
MeterStyle=T
FontFace=#Icons#
Text=$(I 0xE948)
X=128
Y=30
SolidColor=0,0,0,1
ToolTipText=Volume up
LeftMouseUpAction=[!CommandMeasure mVol "ChangeVolume 10"]
"@) -join "`r`n`r`n")

# The dock's stand-in for programs without an icon.
$blank = "$skins\@Resources\app.png"
if (-not (Test-Path $blank)) {
    Add-Type -AssemblyName System.Drawing
    $bitmap = New-Object Drawing.Bitmap 32, 32
    $g = [Drawing.Graphics]::FromImage($bitmap)
    $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb(236, 234, 244)), 2
    $g.DrawRectangle($pen, 4, 6, 24, 20); $g.DrawLine($pen, 4, 12, 28, 12)
    $bitmap.Save($blank, [Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bitmap.Dispose()
}

foreach ($name in 'Clock', 'System', 'Volume') { Set-FileScale "$skins\$name\$name.ini" "NexusOS\$name" }
# Sizes may have changed, so the user's widgets are written again too.
foreach ($f in Get-ChildItem $store -Filter *.json -ErrorAction SilentlyContinue) { Save-NexusWidget (Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json) }

# Positions are only written once, so dragged widgets stay where you put them.
$ini = Join-Path $rm 'Rainmeter.ini'
if (-not (Test-Path $ini) -or -not (Select-String -Path $ini -Pattern 'NexusOS\\Bar' -Quiet)) {
    Add-Type -AssemblyName System.Windows.Forms
    $w = [Windows.Forms.Screen]::PrimaryScreen.Bounds.Width
    $h = [Windows.Forms.Screen]::PrimaryScreen.Bounds.Height
    function Skin($name, $x, $y, $top, $drag) { "[NexusOS\$name]`r`nActive=1`r`nWindowX=$x`r`nWindowY=$y`r`nAlwaysOnTop=$top`r`nDraggable=$drag`r`nSnapEdges=1`r`nKeepOnScreen=1" }
    Save $ini (@("[Rainmeter]`r`nLogging=0`r`nDisableVersionCheck=1`r`nTrayIcon=0",
        (Skin 'Bar' 8 3 1 0), (Skin 'Dock' ([int](($w - 188) / 2)) ($h - 60) 1 0),
        (Skin 'Clock' ($w - 184) 46 -2 1), (Skin 'System' ($w - 184) 136 -2 1), (Skin 'Volume' ($w - 184) 294 -2 1)) -join "`r`n`r`n")
}
