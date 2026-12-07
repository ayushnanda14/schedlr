<#
.SYNOPSIS
  Spike S-1 (PLAN-011): can Anchor read Teams notifications on this PC, and how often does
  something important arrive while you're away from it?

.DESCRIPTION
  Research only. Nothing is sent anywhere: no network calls. Message text is read in memory to
  classify it and is never written to disk. The log keeps only: time, kind (direct, mention,
  channel, meeting, other), whether you were away (no keyboard or mouse input for -AwayMinutes),
  and the text length.

  Run it in Windows PowerShell 5.1 (powershell.exe), not PowerShell 7: only 5.1 can load the
  Windows notification API this uses.

  Modes:
    -Check            Checks access once and lists the notifications Windows holds right now
                      (app names and kinds only). Start here.
    -Watch            Logs Teams notifications to the CSV until you stop it (Ctrl+C).
    -Summary          Prints what the log says, per day and overall.

.EXAMPLE
  powershell.exe -ExecutionPolicy Bypass -File .\teams-toast-probe.ps1 -Check
  powershell.exe -ExecutionPolicy Bypass -File .\teams-toast-probe.ps1 -Watch
  powershell.exe -ExecutionPolicy Bypass -File .\teams-toast-probe.ps1 -Summary
#>
[CmdletBinding(DefaultParameterSetName = 'Check')]
param(
    [Parameter(ParameterSetName = 'Check')] [switch] $Check,
    [Parameter(ParameterSetName = 'Watch')] [switch] $Watch,
    [Parameter(ParameterSetName = 'Summary')] [switch] $Summary,
    [string] $LogPath = (Join-Path $env:LOCALAPPDATA 'AnchorSpike\teams-toasts.csv'),
    [int] $AwayMinutes = 5,
    [int] $PollSeconds = 10
)

$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSEdition -eq 'Core') {
    Write-Error 'Run this in Windows PowerShell 5.1 (powershell.exe); PowerShell 7 cannot load the Windows notification API.'
}

# --- Away detection: seconds since the last keyboard or mouse input ---------------------------
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class AnchorIdle {
    [StructLayout(LayoutKind.Sequential)]
    struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO info);
    public static double Seconds() {
        var info = new LASTINPUTINFO();
        info.cbSize = (uint)Marshal.SizeOf(info);
        if (!GetLastInputInfo(ref info)) return 0;
        return ((uint)Environment.TickCount - info.dwTime) / 1000.0;
    }
}
'@

# --- WinRT plumbing (Windows PowerShell 5.1) ---------------------------------------------------
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.UI.Notifications.Management.UserNotificationListener, Windows.UI.Notifications, ContentType = WindowsRuntime]
$null = [Windows.UI.Notifications.UserNotification, Windows.UI.Notifications, ContentType = WindowsRuntime]
$null = [Windows.UI.Notifications.KnownNotificationBindings, Windows.UI.Notifications, ContentType = WindowsRuntime]

$asTaskGeneric = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1

function Await($operation, [Type] $resultType) {
    $task = $asTaskGeneric.MakeGenericMethod($resultType).Invoke($null, @($operation))
    $null = $task.Wait(-1)
    $task.Result
}

function Get-Listener {
    try {
        $listener = [Windows.UI.Notifications.Management.UserNotificationListener]::Current
    } catch {
        Write-Host "RESULT: the listener is not available to a plain script on this PC ($($_.Exception.Message))." -ForegroundColor Yellow
        Write-Host 'This usually means it needs a packaged (MSIX) app. Note it for S-1 and stop here.'
        exit 2
    }
    $status = $listener.GetAccessStatus()
    if ($status -ne 'Allowed') {
        Write-Host "Access is '$status'. Asking Windows for permission..."
        try {
            $status = Await ($listener.RequestAccessAsync()) ([Windows.UI.Notifications.Management.UserNotificationListenerAccessStatus])
        } catch {
            Write-Host "Asking failed: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
    if ($status -ne 'Allowed') {
        Write-Host "RESULT: access is '$status'." -ForegroundColor Yellow
        Write-Host 'Check Settings > Privacy & security > Notifications ("Let apps access your notifications"). If it is'
        Write-Host 'greyed out, your organisation blocks it; note that for S-1.'
        exit 3
    }
    $listener
}

function Get-Toasts($listener) {
    Await ($listener.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)) `
        ([System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]])
}

function Read-Toast($toast) {
    $app = try { $toast.AppInfo.DisplayInfo.DisplayName } catch { 'unknown' }
    $texts = @()
    try {
        $binding = $toast.Notification.Visual.GetBinding([Windows.UI.Notifications.KnownNotificationBindings]::ToastGeneric)
        if ($binding) { $texts = @($binding.GetTextElements() | ForEach-Object { $_.Text }) }
    } catch { }
    [pscustomobject]@{
        Id      = $toast.Id
        App     = $app
        Created = $toast.CreationTime.LocalDateTime
        Title   = ($texts | Select-Object -First 1)
        Body    = (($texts | Select-Object -Skip 1) -join ' ')
    }
}

function Test-Teams($app) { $app -match 'Teams' }

# Rough rules, refined during the spike. Text is used here only, never stored.
function Get-Kind($item) {
    $all = "$($item.Title) $($item.Body)"
    if ($all -match 'mentioned you|@') { return 'mention' }
    if ($all -match 'meeting|is starting|invited you|calling you|missed call') { return 'meeting' }
    if ($item.Title -match ' in |posted in|replied in') { return 'channel' }
    if ($item.Title) { return 'direct' }
    'other'
}

switch ($PSCmdlet.ParameterSetName) {
    'Check' {
        $listener = Get-Listener
        $items = @(Get-Toasts $listener | ForEach-Object { Read-Toast $_ })
        Write-Host "RESULT: access allowed. Windows holds $($items.Count) notification(s) right now." -ForegroundColor Green
        $items | Group-Object App | ForEach-Object { Write-Host ("  {0}: {1}" -f $_.Name, $_.Count) }
        $teams = @($items | Where-Object { Test-Teams $_.App })
        if ($teams.Count -eq 0) {
            Write-Host 'No Teams notifications in the list. Send yourself a Teams message from another account or ask a'
            Write-Host 'colleague to, with Teams set to Settings > Notifications > Notification style: Windows. Then run -Check again.'
        } else {
            Write-Host 'Teams notifications found; kinds as classified (no text shown):'
            $teams | ForEach-Object { Write-Host ("  {0:HH:mm}  {1}  title {2} chars, body {3} chars" -f $_.Created, (Get-Kind $_), "$($_.Title)".Length, "$($_.Body)".Length) }
        }
    }
    'Watch' {
        $listener = Get-Listener
        $dir = Split-Path $LogPath
        if (-not (Test-Path $dir)) { $null = New-Item -ItemType Directory -Path $dir }
        if (-not (Test-Path $LogPath)) { 'time,kind,away,idleSeconds,textLength' | Set-Content -Path $LogPath -Encoding UTF8 }
        $seen = New-Object 'System.Collections.Generic.HashSet[uint32]'
        foreach ($t in (Get-Toasts $listener)) { $null = $seen.Add($t.Id) }  # ignore what's already there
        Write-Host "Watching Teams notifications every $PollSeconds s. Log: $LogPath (Ctrl+C to stop)."
        while ($true) {
            Start-Sleep -Seconds $PollSeconds
            $idle = [AnchorIdle]::Seconds()
            foreach ($t in (Get-Toasts $listener)) {
                if (-not $seen.Add($t.Id)) { continue }
                $item = Read-Toast $t
                if (-not (Test-Teams $item.App)) { continue }
                $away = $idle -ge ($AwayMinutes * 60)
                $line = '{0:yyyy-MM-ddTHH:mm:ss},{1},{2},{3:0},{4}' -f $item.Created, (Get-Kind $item), $away.ToString().ToLower(), $idle, ("$($item.Title) $($item.Body)".Length)
                Add-Content -Path $LogPath -Value $line -Encoding UTF8
                Write-Host $line
            }
        }
    }
    'Summary' {
        if (-not (Test-Path $LogPath)) { Write-Error "No log at $LogPath yet. Run -Watch first." }
        $rows = @(Import-Csv $LogPath)
        $important = @($rows | Where-Object { $_.kind -in 'direct', 'mention', 'meeting' })
        $missed = @($important | Where-Object { $_.away -eq 'true' })
        $days = @($rows | ForEach-Object { $_.time.Substring(0, 10) } | Sort-Object -Unique)
        Write-Host "Days logged: $($days.Count)   Teams notifications: $($rows.Count)   Important (direct, mention, meeting): $($important.Count)"
        Write-Host "Important while you were away from the PC: $($missed.Count)" -ForegroundColor Cyan
        $rows | Group-Object kind | ForEach-Object { Write-Host ("  {0}: {1}" -f $_.Name, $_.Count) }
        foreach ($day in $days) {
            $d = @($missed | Where-Object { $_.time.StartsWith($day) })
            Write-Host ("  {0}: {1} important while away" -f $day, $d.Count)
        }
    }
}
