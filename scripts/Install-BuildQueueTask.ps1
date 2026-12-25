param(
    [string]$TaskName = 'AgyBuildQueue',
    [int]$IntervalMinutes = 1
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$queueDir = Join-Path $env:LOCALAPPDATA 'agy-tasks'
if (-not (Test-Path -LiteralPath $queueDir)) {
    New-Item -ItemType Directory -Path $queueDir -Force | Out-Null
}

$localVbsPath = Join-Path $queueDir 'Run-BuildQueue-Hidden.vbs'
$targetScript = (Join-Path $PSScriptRoot 'Invoke-BuildQueue.ps1').Replace('"', '""')
$vbsContent = @"
Option Explicit

Dim fso, targetScript, shell, cmd
targetScript = "$targetScript"
Set fso = CreateObject("Scripting.FileSystemObject")
If Not fso.FileExists(targetScript) Then
    WScript.Quit 0
End If

Set shell = CreateObject("WScript.Shell")
cmd = "pwsh.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & targetScript & """"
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
    -ExecutionTimeLimit (New-TimeSpan -Hours 4)

$tickAction = New-ScheduledTaskAction -Execute $wscriptPath -Argument "`"$localVbsPath`""
$tickTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes ([math]::Max(1, $IntervalMinutes)))
Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $tickAction `
    -Trigger $tickTrigger `
    -Principal $principal `
    -Settings $settings `
    -Description 'Drains queued build tasks sequentially whenever no heavy build process is running.' `
    -Force | Out-Null

Write-Output "Registered scheduled task '$TaskName' for $userId."
