param(
    [string]$QueueDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JsonTaskQueue.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'BuildQueueCore.psm1') -Force

$resolvedDir = Resolve-AgyTasksQueueDir $QueueDir
if (-not (Test-Path -LiteralPath $resolvedDir)) {
    New-Item -ItemType Directory -Path $resolvedDir -Force | Out-Null
}
$logPath = Join-Path $resolvedDir 'build-queue.log'

function Write-BuildQueueLog {
    param([string]$Message)
    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Add-Content -LiteralPath $logPath -Value "[$stamp] $Message" -Encoding UTF8
}

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($false, 'Global\AgyBuildQueue_RunMutex', [ref]$createdNew)
$acquired = $false
try {
    try {
        $acquired = $mutex.WaitOne(0)
    } catch [System.Threading.AbandonedMutexException] {
        $acquired = $true
    }
    if (-not $acquired) { exit 0 }

    while ($true) {
        $open = @(Get-AgyOpenTasks -QueueDir $QueueDir -Trigger 'build' -SortOrder 'Oldest')
        $next = Select-NextBuildQueueTask -Tasks $open
        if ($null -eq $next) { break }

        if (Test-HeavyBuildProcessRunning) {
            Write-BuildQueueLog "Waiting: heavy build running; next='$($next.Title)'"
            break
        }

        $null = Complete-AgyTask -QueueDir $QueueDir -IdOrKey $next.Id -CompletedBy 'build-queue' -Outcome 'Started by build queue'
        Write-BuildQueueLog "Starting [$($next.Id)] $($next.Title)"
        $pushed = $false
        try {
            if (-not [string]::IsNullOrWhiteSpace($next.Cwd) -and (Test-Path -LiteralPath $next.Cwd)) {
                Push-Location -LiteralPath $next.Cwd
                $pushed = $true
            }
            Invoke-AgyTaskCommand -Command $next.Command
            Write-BuildQueueLog "Finished [$($next.Id)] exit=$LASTEXITCODE"
        } catch {
            Write-BuildQueueLog "Failed [$($next.Id)] error=$($_.Exception.Message)"
        } finally {
            if ($pushed) { Pop-Location }
        }
        Start-Sleep -Seconds 2
    }

    if (Test-Path -LiteralPath $logPath) {
        $lines = @(Get-Content -LiteralPath $logPath -Encoding UTF8)
        if ($lines.Count -gt 200) {
            $lines[($lines.Count - 200)..($lines.Count - 1)] | Set-Content -LiteralPath $logPath -Encoding UTF8
        }
    }
} finally {
    if ($acquired) {
        try { $mutex.ReleaseMutex() } catch { }
    }
    $mutex.Dispose()
}
