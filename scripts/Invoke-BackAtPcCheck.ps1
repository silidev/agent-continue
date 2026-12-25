param(
    [ValidateSet('Tick', 'Unlock', 'Manual')][string]$Event = 'Tick',
    [int]$MinIdleSeconds = 300,
    [int]$Port = 47821,
    [string]$QueueDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JsonTaskQueue.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'BackAtPcCore.psm1') -Force

$openTasks = @(Get-AgyOpenTasks -QueueDir $QueueDir -Trigger 'back-at-pc' -SortOrder 'Oldest')
$state = Get-BackAtPcState -QueueDir $QueueDir

if ($openTasks.Count -eq 0 -and $Event -ne 'Manual') {
    if ($state.wasIdle) {
        $state.wasIdle = $false
        Save-BackAtPcState -State $state -QueueDir $QueueDir
    }
    exit 0
}

$idleSec = if ($Event -eq 'Tick') { Get-UserIdleSeconds } else { 0 }
$decision = Test-ShouldShowBackAtPc `
    -OpenTasks $openTasks `
    -State $state `
    -IdleSeconds $idleSec `
    -Event $Event `
    -MinIdleSeconds $MinIdleSeconds

Save-BackAtPcState -State $decision.NextState -QueueDir $QueueDir

if ($decision.ShouldShow) {
    $uiScript = Join-Path $PSScriptRoot 'Start-BackAtPcUi.ps1'
    $argList = @('-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $uiScript, '-Port', "$Port")
    if ($QueueDir) { $argList += @('-QueueDir', $QueueDir) }
    Start-Process -FilePath 'pwsh.exe' -ArgumentList $argList -WindowStyle Hidden | Out-Null
}
