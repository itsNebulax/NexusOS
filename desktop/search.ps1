# File search through the Windows Search index, on its own thread so typing never waits. Dot-sourced by launcher.ps1.
$searchCode = {
    param($term)
    if (-not $global:connection -or $global:connection.State -ne 'Open') {
        $global:connection = New-Object Data.OleDb.OleDbConnection("Provider=Search.CollatorDSO;Extended Properties='Application=Windows';")
        $global:connection.Open()
    }
    $query = $global:connection.CreateCommand(); $query.CommandTimeout = 3
    $query.CommandText = "SELECT TOP 12 System.ItemPathDisplay FROM SystemIndex WHERE SCOPE='file:' AND System.FileName LIKE '%$term%' ORDER BY System.DateModified DESC"
    $reader = $query.ExecuteReader()
    try { while ($reader.Read()) { [string]$reader[0] } } finally { $reader.Close() }
}
$searchSpace = [runspacefactory]::CreateRunspace(); $searchSpace.Open()
$script:pending = $null
# Characters that would change the query or act as wildcards are dropped.
function Get-SearchTerm($text) { ($text -replace "['%_\[\]\x00-\x1f]", '').Trim() }
$searchPoll = New-Object Windows.Threading.DispatcherTimer
$searchPoll.Interval = [TimeSpan]::FromMilliseconds(60)
$searchPoll.Add_Tick({
    $job = $script:pending
    if (-not $job) {
        # Nothing running: start the latest text, once.
        $term = Get-SearchTerm $q.Text
        if ($term.Length -lt 2 -or $term -ceq $script:searched) { $searchPoll.Stop(); return }
        $script:searched = $term
        $shell = [powershell]::Create(); $shell.Runspace = $searchSpace
        $null = $shell.AddScript($searchCode.ToString()).AddArgument($term)
        $script:pending = @{ term = $term; shell = $shell; run = $shell.BeginInvoke() }
        return
    }
    if (-not $job.run.IsCompleted) { return }
    $files = @(); try { $files = @($job.shell.EndInvoke($job.run)) } catch { Write-Trace "search: $($_.Exception.Message)" }
    $job.shell.Dispose(); $script:pending = $null
    # Typing moved on while this ran: the next tick searches again.
    if ($job.term -cne (Get-SearchTerm $q.Text) -or -not $files) { return }
    foreach ($row in @($list.Items | Where-Object { $_.Tag -and $_.Tag[0] -eq 'none' })) { $list.Items.Remove($row) }
    $null = $list.Items.Add((Header 'Files'))
    foreach ($f in $files) { $null = $list.Items.Add((Row ([IO.Path]::GetFileName($f)) $null 'file' $f (Split-Path (Split-Path $f) -Leaf))) }
    if ($list.SelectedIndex -lt 0) { for ($i = 0; $i -lt $list.Items.Count; $i++) { if ($list.Items[$i].IsEnabled) { $list.SelectedIndex = $i; break } } }
})
function Start-FileSearch { $script:searched = $null; $searchPoll.Stop(); $searchPoll.Start() }
