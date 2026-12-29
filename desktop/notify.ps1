# Reads what Windows is holding in its notification center, on another thread; nothing is stored.
# Dot-sourced by hub-desktop.ps1 and quick.ps1.
$notifyCode = {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.UI.Notifications.Management.UserNotificationListener, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $null = [Windows.UI.Notifications.UserNotification, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
    $operation = [Windows.UI.Notifications.Management.UserNotificationListener]::Current.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)
    $task = $asTask.MakeGenericMethod([Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]).Invoke($null, @($operation))
    if (-not $task.Wait(5000)) { throw 'Windows did not answer.' }
    foreach ($n in @($task.Result) | Sort-Object CreationTime -Descending | Select-Object -First 30) {
        $lines = @($n.Notification.Visual.GetBinding('ToastGeneric').GetTextElements() | ForEach-Object Text)
        [pscustomobject]@{ app = $n.AppInfo.DisplayInfo.DisplayName; time = $n.CreationTime.ToString('ddd HH:mm'); title = [string]$lines[0]; body = ($lines | Select-Object -Skip 1) -join ' ' }
    }
}
