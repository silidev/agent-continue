<#
.SYNOPSIS
    CLI for the unified agent task queue (%LOCALAPPDATA%\agy-tasks\).
    Usage:
      agent-task add -Title <t> -Triggers <c,idle,...> [-Command <cmd>] [-Cwd <dir>] [-Prompt <p>] [-DedupeKey <k>] [-ConversationId <id>] [-ExpiresHours <h>]
      agent-task list [-Trigger <c|idle|cua-idle>]
      agent-task done <id|dedupeKey> [-By <source>] [-Outcome <text>] [-Status done|cancelled]
      agent-task clear [-Trigger <t>]
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Action = 'list',
    [Parameter(Position = 1)][string]$Target = '',
    [string]$Title = '',
    [string[]]$Triggers = @(),
    [string]$Trigger = '',
    [string]$Command = '',
    [string]$Cwd = '',
    [string]$Prompt = '',
    [string]$DedupeKey = '',
    [string]$ConversationId = '',
    [double]$ExpiresHours = 0,
    [string]$By = 'chat',
    [string]$Outcome = '',
    [ValidateSet('done', 'cancelled')][string]$Status = 'done',
    [string]$QueueDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JsonTaskQueue.psm1') -Force

switch ($Action.ToLowerInvariant()) {
    'add' {
        $trigs = if ($Triggers.Count -gt 0) { $Triggers } elseif ($Trigger) { @($Trigger) } else { @() }
        $t = Add-AgyTask -QueueDir $QueueDir -Title $Title -Triggers $trigs -Command $Command -Cwd $Cwd -Prompt $Prompt -DedupeKey $DedupeKey -ConversationId $ConversationId -ExpiresHours $ExpiresHours
        $keyText = if ($t.DedupeKey) { " key=$($t.DedupeKey)" } else { '' }
        if ($t.Triggers -contains 'back-at-pc' -and -not $Prompt) {
            Write-Warning 'back-at-pc task without -Prompt: a fresh AGY session gets only a generic fallback text. Re-add with a self-contained -Prompt (same -DedupeKey replaces).'
        }
        Write-Host "[agent-task] Added $($t.Id) [$($t.Triggers -join ', ')]$keyText :: $($t.Title)"
        if ($t.Triggers -contains 'build') {
            Import-Module (Join-Path $PSScriptRoot 'BuildQueueCore.psm1') -Force
            $null = Start-AgyBuildQueueDrain
        }
    }
    'list' {
        $items = @(Get-AgyOpenTasks -QueueDir $QueueDir -Trigger $Trigger -SortOrder 'Newest')
        if ($items.Count -eq 0) {
            Write-Host '[agent-task] No open tasks.'
            exit 0
        }
        foreach ($item in $items) {
            $tag = "[$($item.Triggers -join ', ')]"
            $key = if ($item.DedupeKey) { " ($($item.DedupeKey))" } else { '' }
            Write-Host "$tag $($item.Id)$key ($($item.AgeMinutes)m ago) :: $($item.Title)"
            if ($item.Command) { Write-Host "    > $($item.Command)" }
            if ($item.Cwd) { Write-Host "    @ $($item.Cwd)" }
        }
    }
    'done' {
        if (-not $Target) { throw 'Specify task id or dedupeKey.' }
        $done = @(Complete-AgyTask -QueueDir $QueueDir -IdOrKey $Target -CompletedBy $By -Outcome $Outcome -Status $Status)
        if ($done.Count -eq 0) {
            Write-Host "[agent-task] No matching open task for '$Target'."
            exit 1
        }
        Write-Host "[agent-task] Completed ($Status by $By): $($done -join ', ')"
    }
    'clear' {
        $count = Clear-AgyOpenTasks -QueueDir $QueueDir -Trigger $Trigger
        Write-Host "[agent-task] Cleared $count task(s)."
    }
    default {
        throw "Unknown action '$Action'. Use: add, list, done, clear."
    }
}
