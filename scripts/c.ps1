<#
.SYNOPSIS
    "Continue" runner (c) - executes pending local script actions queued in
    %LOCALAPPDATA%\agy-tasks\ with trigger 'c' without starting a new agent turn.
    Usage: c [? | all | clear]
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Mode
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JsonTaskQueue.psm1') -Force

function Get-RuleWidth {
    try {
        $w = $Host.UI.RawUI.WindowSize.Width
        if ($w -gt 0) { return [Math]::Min(72, [Math]::Max(40, $w - 2)) }
    } catch {}
    return 60
}

function Write-Rule {
    param([ConsoleColor]$Color = 'DarkGray')
    $char = [char]0x2500
    Write-Host ([string]::new($char, (Get-RuleWidth))) -ForegroundColor $Color
}

function Format-AgeText {
    param([double]$Minutes)
    if ($Minutes -lt 1) { return '<1m' }
    if ($Minutes -lt 60) { return "$([Math]::Round($Minutes))m" }
    return "$([Math]::Round($Minutes / 60, 1))h"
}

function Write-Header {
    param([string]$Tag, [string]$Text, [ConsoleColor]$TagColor = 'Cyan')
    Write-Host ''
    Write-Rule -Color DarkCyan
    Write-Host "[$Tag] " -ForegroundColor $TagColor -NoNewline
    Write-Host $Text -ForegroundColor White
    Write-Rule -Color DarkCyan
}

function Write-TaskEntry {
    param(
        [Parameter(Mandatory)]$Entry,
        [string]$Prefix = '[c]',
        [switch]$AlwaysShowTriggers,
        [switch]$ShowKey
    )
    $extra = @($Entry.Triggers | Where-Object { $_ -ne 'c' })
    $showTrig = $AlwaysShowTriggers -or $extra.Count -gt 0
    $ageColor = if ($Entry.AgeMinutes -gt 15) { 'Yellow' } else { 'DarkGray' }

    Write-Host "$Prefix " -ForegroundColor Cyan -NoNewline
    if ($showTrig) {
        Write-Host "[$($Entry.Triggers -join ', ')] " -ForegroundColor Magenta -NoNewline
    }
    Write-Host $Entry.Title -ForegroundColor White -NoNewline
    if ($ShowKey -and $Entry.DedupeKey) {
        Write-Host " ($($Entry.DedupeKey))" -ForegroundColor DarkGray -NoNewline
    }
    Write-Host "  $(Format-AgeText $Entry.AgeMinutes) ago" -ForegroundColor $ageColor

    if ($Entry.Command) {
        Write-Host '    > ' -ForegroundColor DarkGreen -NoNewline
        Write-Host $Entry.Command -ForegroundColor Green
    }
    if ($Entry.Cwd) {
        Write-Host '    @ ' -ForegroundColor DarkCyan -NoNewline
        Write-Host $Entry.Cwd -ForegroundColor DarkGray
    }
}

function Read-StyledChoice {
    param([string]$Label, [string]$Hint, [ConsoleColor]$LabelColor = 'Yellow')
    Write-Rule -Color DarkGray
    Write-Host $Label -ForegroundColor $LabelColor -NoNewline
    if ($Hint) {
        Write-Host " $Hint" -ForegroundColor DarkGray -NoNewline
    }
    Write-Host ' ' -NoNewline
    return Read-Host
}

if ($Mode -eq 'all') {
    $all = @(Get-AgyOpenTasks -SortOrder 'Newest')
    if ($all.Count -eq 0) {
        Write-Host '[tasks] ' -ForegroundColor Cyan -NoNewline
        Write-Host 'Nothing open.' -ForegroundColor DarkGray
        exit 0
    }
    Write-Header -Tag 'tasks' -Text "$($all.Count) open task(s)"
    for ($i = 0; $i -lt $all.Count; $i++) {
        if ($i -gt 0) { Write-Rule -Color DarkGray }
        Write-TaskEntry -Entry $all[$i] -Prefix "[$($i + 1)]" -AlwaysShowTriggers -ShowKey
    }
    Write-Rule -Color DarkCyan
    Write-Host ''
    exit 0
}

if ($Mode -eq 'clear') {
    $removed = Clear-AgyOpenTasks -Trigger 'c'
    Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
    Write-Host "Cleared $removed pending action(s)." -ForegroundColor Green
    exit 0
}

$entries = @(Get-AgyOpenTasks -Trigger 'c' -SortOrder 'Newest')
if ($entries.Count -eq 0) {
    Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
    Write-Host 'Nothing pending.' -ForegroundColor DarkGray
    exit 0
}

if ($entries.Count -eq 1) {
    $selected = $entries[0]
    Write-Header -Tag 'c' -Text '1 pending action'
    Write-TaskEntry -Entry $selected -Prefix '[1]'
    if ($Mode -eq '?') {
        Write-Rule -Color DarkCyan
        Write-Host ''
        exit 0
    }

    if ($selected.AgeMinutes -gt 15) {
        $age = Format-AgeText $selected.AgeMinutes
        $reply = Read-StyledChoice -Label "Pending action is $age old. Run anyway?" -Hint '[Y/n]' -LabelColor Yellow
    } else {
        $reply = Read-StyledChoice -Label 'Run this action?' -Hint '[Y/n]' -LabelColor Green
    }
    if ($reply -and $reply -notmatch '^(y|yes|j|ja)$') {
        Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
        Write-Host 'Aborted (pending action kept; run "c clear" to discard).' -ForegroundColor Yellow
        exit 1
    }
    $selectedList = @($selected)
} else {
    Write-Header -Tag 'c' -Text "$($entries.Count) pending actions"
    for ($i = 0; $i -lt $entries.Count; $i++) {
        if ($i -gt 0) { Write-Rule -Color DarkGray }
        Write-TaskEntry -Entry $entries[$i] -Prefix "[$($i + 1)]"
    }
    if ($Mode -eq '?') {
        Write-Rule -Color DarkCyan
        Write-Host ''
        exit 0
    }

    $reply = (Read-StyledChoice -Label 'Select action(s)' -Hint "[1-$($entries.Count), e.g. 1 2, a=clear all, Enter=cancel]" -LabelColor Yellow).Trim()
    if (-not $reply -or $reply -match '^(c|cancel|n|no|nein)$') {
        Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
        Write-Host 'Aborted (pending actions kept).' -ForegroundColor Yellow
        exit 1
    }
    if ($reply -eq 'a') {
        $removed = Clear-AgyOpenTasks -Trigger 'c'
        Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
        Write-Host "Cleared $removed pending actions." -ForegroundColor Green
        exit 0
    }
    $indices = @(Resolve-AgyTaskSelection -InputText $reply -MaxIndex $entries.Count)
    if ($indices.Count -eq 0) {
        Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
        Write-Host "Invalid selection '$reply' (pending actions kept)." -ForegroundColor Red
        exit 1
    }
    $selectedList = @($indices | ForEach-Object { $entries[$_ - 1] })
}

$step = 0
$total = $selectedList.Count
$lastFailCode = 0
$failedTitles = New-Object System.Collections.Generic.List[string]

foreach ($item in $selectedList) {
    $step++
    Complete-AgyTask -IdOrKey $item.Id -CompletedBy 'c' -Outcome 'Executed via c shim' | Out-Null

    Write-Rule -Color DarkCyan
    Write-Host ([char]0x25B6 + ' ') -ForegroundColor Green -NoNewline
    if ($total -gt 1) {
        Write-Host "[$step/$total] " -ForegroundColor Cyan -NoNewline
    }
    Write-Host $item.Title -ForegroundColor White
    Write-Host ''

    $pushed = $false
    if ($item.Cwd -and (Test-Path -LiteralPath $item.Cwd)) {
        Push-Location -LiteralPath $item.Cwd
        $pushed = $true
    }

    $exitCode = 0
    try {
        Invoke-AgyTaskCommand -Command $item.Command
        $exitCode = $LASTEXITCODE
    } finally {
        if ($pushed) { Pop-Location }
    }

    if ($exitCode -ne 0) {
        $lastFailCode = $exitCode
        $failedTitles.Add($item.Title)
        if ($step -lt $total) {
            Write-Host ''
            Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
            Write-Host "Action [$step/$total] exited with code $exitCode; continuing with next action." -ForegroundColor Yellow
        }
    }
}

if ($total -gt 1) {
    Write-Host ''
    Write-Rule -Color DarkCyan
    if ($failedTitles.Count -eq 0) {
        Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
        Write-Host "All $total actions completed successfully." -ForegroundColor Green
    } else {
        Write-Host '[c] ' -ForegroundColor Cyan -NoNewline
        Write-Host "$($failedTitles.Count)/$total action(s) failed: $($failedTitles -join '; ')" -ForegroundColor Red
    }
}

exit $lastFailCode
