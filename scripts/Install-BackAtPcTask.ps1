param(
    [string]$TaskName = 'AgyBackAtPc',
    [int]$IntervalMinutes = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$queueDir = Join-Path $env:LOCALAPPDATA 'agy-tasks'
if (-not (Test-Path -LiteralPath $queueDir)) {
    New-Item -ItemType Directory -Path $queueDir -Force | Out-Null
}

$localVbsPath = Join-Path $queueDir 'Run-BackAtPc-Hidden.vbs'
$targetScript = (Join-Path $PSScriptRoot 'Invoke-BackAtPcCheck.ps1').Replace('"', '""')
$vbsContent = @"
Option Explicit

Dim fso, targetScript, shell, ev, cmd
targetScript = "$targetScript"
Set fso = CreateObject("Scripting.FileSystemObject")
If Not fso.FileExists(targetScript) Then
    WScript.Quit 0
End If

ev = "Tick"
If WScript.Arguments.Count > 0 Then
    ev = WScript.Arguments(0)
End If

Set shell = CreateObject("WScript.Shell")
cmd = "pwsh.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & targetScript & """ -Event " & ev
shell.Run cmd, 0, False
"@
[System.IO.File]::WriteAllText($localVbsPath, $vbsContent, [System.Text.Encoding]::Default)

$wscriptPath = Join-Path $env:WINDIR 'System32\wscript.exe'
$userId = "$env:USERDOMAIN\$env:USERNAME"
$principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 5)

$tickAction = New-ScheduledTaskAction -Execute $wscriptPath -Argument "`"$localVbsPath`" Tick"
$tickTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes ([math]::Max(1, $IntervalMinutes)))
Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $tickAction `
    -Trigger $tickTrigger `
    -Principal $principal `
    -Settings $settings `
    -Description 'Checks for open back-at-pc tasks when the user returns from idle.' `
    -Force | Out-Null

$unlockTaskName = "$TaskName-Unlock"
$unlockAction = New-ScheduledTaskAction -Execute $wscriptPath -Argument "`"$localVbsPath`" Unlock"
$stateChangeClass = Get-CimClass -ClassName 'MSFT_TaskSessionStateChangeTrigger' -Namespace 'Root/Microsoft/Windows/TaskScheduler'
$unlockTrigger = New-CimInstance -CimClass $stateChangeClass -ClientOnly
$unlockTrigger.StateChange = 8
$unlockTrigger.UserId = $userId
$unlockTrigger.Enabled = $true

Register-ScheduledTask `
    -TaskName $unlockTaskName `
    -Action $unlockAction `
    -Trigger $unlockTrigger `
    -Principal $principal `
    -Settings $settings `
    -Description 'Opens back-at-pc tasks when the Windows session is unlocked.' `
    -Force | Out-Null

Write-Output "Registered scheduled tasks '$TaskName' and '$unlockTaskName' for $userId."
