# One connection to GlazeWM's own local socket, in place of starting its command line program for every
# question. Dot-sourced by balanced.ps1, which supplies $cli as the fallback.
$script:ask = $null

function Open-WmSocket {
    $socket = New-Object Net.WebSockets.ClientWebSocket
    $limit = New-Object Threading.CancellationTokenSource 2000
    $socket.ConnectAsync([uri]'ws://127.0.0.1:6123', $limit.Token).Wait()
    $socket
}
function Send-WmText($socket, $text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($text)
    $limit = New-Object Threading.CancellationTokenSource 2000
    $socket.SendAsync((New-Object ArraySegment[byte] (, $bytes)), 'Text', $true, $limit.Token).Wait()
}
# A question and its answer, such as 'query windows', or a command such as 'command set-tiling-direction vertical'.
function Invoke-Wm([string]$message) {
    try {
        if (-not $script:ask -or $script:ask.State -ne 'Open') { $script:ask = Open-WmSocket }
        Send-WmText $script:ask $message
        $limit = New-Object Threading.CancellationTokenSource 2000
        $buffer = New-Object byte[] 65536
        $whole = New-Object IO.MemoryStream
        do {
            $read = $script:ask.ReceiveAsync((New-Object ArraySegment[byte] (, $buffer)), $limit.Token)
            $read.Wait()
            $whole.Write($buffer, 0, $read.Result.Count)
        } until ($read.Result.EndOfMessage)
        ([Text.Encoding]::UTF8.GetString($whole.ToArray()) | ConvertFrom-Json).data
    } catch {
        if ($script:ask) { $script:ask.Dispose(); $script:ask = $null }
        (& $cli ($message -split ' ') | ConvertFrom-Json).data
    }
}

# Events arrive on a second connection; the timer collects them without waiting.
function Start-WmEvents($names) {
    $script:eventBuffer = New-Object byte[] 65536
    $script:eventText = New-Object IO.MemoryStream
    try {
        $script:events = Open-WmSocket
        Send-WmText $script:events "sub --events $names"
        $script:eventRead = $script:events.ReceiveAsync((New-Object ArraySegment[byte] (, $script:eventBuffer)), [Threading.CancellationToken]::None)
    } catch { $script:events = $null }
}
function Test-WmEvents { $script:events -and $script:events.State -eq 'Open' -and -not $script:eventRead.IsFaulted }
# Whole event messages that have arrived since the last call.
function Read-WmEvents {
    while ($script:events -and $script:eventRead.IsCompleted -and -not $script:eventRead.IsFaulted -and -not $script:eventRead.IsCanceled) {
        $part = $script:eventRead.Result
        if ($part.MessageType -eq 'Close') { $script:events.Dispose(); $script:events = $null; return }
        $script:eventText.Write($script:eventBuffer, 0, $part.Count)
        if ($part.EndOfMessage) {
            $text = [Text.Encoding]::UTF8.GetString($script:eventText.ToArray())
            $script:eventText.SetLength(0)
            if ($text.StartsWith('{"messageType":"event_subscription"')) { $text }
        }
        $script:eventRead = $script:events.ReceiveAsync((New-Object ArraySegment[byte] (, $script:eventBuffer)), [Threading.CancellationToken]::None)
    }
}
function Stop-WmEvents { if ($script:events) { $script:events.Dispose(); $script:events = $null } }
