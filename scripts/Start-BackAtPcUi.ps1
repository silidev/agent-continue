param(
    [int]$Port = 47821,
    [int]$IdleTimeoutMinutes = 30,
    [switch]$NoBrowser,
    [string]$QueueDir = '',
    [string]$AgyCommand = 'agy'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JsonTaskQueue.psm1') -Force

$baseUrl = "http://127.0.0.1:$Port/"
try {
    $ping = Invoke-RestMethod -Uri "${baseUrl}api/ping" -TimeoutSec 1 -ErrorAction Stop
    if ($ping -and $ping.ok) {
        if (-not $NoBrowser) { Start-Process $baseUrl | Out-Null }
        exit 0
    }
} catch { }

function Write-HttpResponse {
    param(
        $Response,
        [int]$StatusCode,
        [string]$ContentType,
        [string]$Body
    )
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    $Response.StatusCode = $StatusCode
    $Response.ContentType = "$ContentType; charset=utf-8"
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Read-JsonBody {
    param($Request)
    $reader = New-Object System.IO.StreamReader($Request.InputStream, [System.Text.Encoding]::UTF8)
    try {
        $raw = $reader.ReadToEnd()
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        return ($raw | ConvertFrom-Json)
    } finally {
        $reader.Dispose()
    }
}

function Start-AgyConversationTask {
    param($Task, [string]$AgyCmd, [string]$QDir)
    $text = Get-AgyLaunchText -Task $Task
    Start-Process -FilePath $AgyCmd -ArgumentList @('--print', $text) -WindowStyle Hidden | Out-Null
    Complete-AgyTask -QueueDir $QDir -IdOrKey $Task.Id -CompletedBy 'back-at-pc-launch' | Out-Null
}

$htmlPath = Join-Path $PSScriptRoot 'BackAtPcUi.html'
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($baseUrl)
$listener.Start()

if (-not $NoBrowser) {
    Start-Process $baseUrl | Out-Null
}

$lastActivity = Get-Date
$timeoutSpan = [TimeSpan]::FromMinutes([math]::Max(1, $IdleTimeoutMinutes))

try {
    $pendingTask = $listener.GetContextAsync()
    while ($listener.IsListening) {
        if (-not $pendingTask.Wait(2000)) {
            if (((Get-Date) - $lastActivity) -ge $timeoutSpan) { break }
            continue
        }
        $lastActivity = Get-Date
        $ctx = $pendingTask.Result
        $pendingTask = $listener.GetContextAsync()
        $req = $ctx.Request
        $res = $ctx.Response
        $path = $req.Url.AbsolutePath.ToLowerInvariant()

        try {
            if ($req.HttpMethod -eq 'GET' -and $path -eq '/') {
                $html = [System.IO.File]::ReadAllText($htmlPath, [System.Text.Encoding]::UTF8)
                Write-HttpResponse -Response $res -StatusCode 200 -ContentType 'text/html' -Body $html
            } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/api/ping') {
                Write-HttpResponse -Response $res -StatusCode 200 -ContentType 'application/json' -Body '{"ok":true}'
            } elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/api/tasks') {
                $tasks = @(Get-AgyOpenTasks -QueueDir $QueueDir -Trigger 'back-at-pc' -SortOrder 'Oldest' | ForEach-Object {
                    $_ | Add-Member -NotePropertyName LaunchText -NotePropertyValue (Get-AgyLaunchText -Task $_) -Force -PassThru
                })
                $json = ConvertTo-Json -InputObject @($tasks) -Depth 4
                Write-HttpResponse -Response $res -StatusCode 200 -ContentType 'application/json' -Body $json
            } elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/api/done') {
                $body = Read-JsonBody -Request $req
                $done = @(Complete-AgyTask -QueueDir $QueueDir -IdOrKey ([string]$body.id) -CompletedBy 'back-at-pc-ui')
                $json = ConvertTo-Json -InputObject @{ ok = ($done.Count -gt 0); completed = @($done) } -Compress
                Write-HttpResponse -Response $res -StatusCode 200 -ContentType 'application/json' -Body $json
            } elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/api/launch') {
                $body = Read-JsonBody -Request $req
                $targetId = [string]$body.id
                $task = @(Get-AgyOpenTasks -QueueDir $QueueDir -Trigger 'back-at-pc') | Where-Object { $_.Id -eq $targetId } | Select-Object -First 1
                if (-not $task) {
                    Write-HttpResponse -Response $res -StatusCode 404 -ContentType 'application/json' -Body '{"error":"Task not found"}'
                    continue
                }
                if ([string]::IsNullOrWhiteSpace($task.Prompt)) {
                    Write-HttpResponse -Response $res -StatusCode 400 -ContentType 'application/json' -Body '{"error":"Task has no AGY prompt"}'
                    continue
                }
                Start-AgyConversationTask -Task $task -AgyCmd $AgyCommand -QDir $QueueDir
                Write-HttpResponse -Response $res -StatusCode 200 -ContentType 'application/json' -Body '{"ok":true}'
            } elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/api/launch-all') {
                $tasks = @(Get-AgyOpenTasks -QueueDir $QueueDir -Trigger 'back-at-pc' -SortOrder 'Oldest' | Where-Object {
                    -not [string]::IsNullOrWhiteSpace($_.Prompt)
                })
                foreach ($t in $tasks) {
                    Start-AgyConversationTask -Task $t -AgyCmd $AgyCommand -QDir $QueueDir
                }
                $json = ConvertTo-Json -InputObject @{ ok = $true; launched = $tasks.Count } -Compress
                Write-HttpResponse -Response $res -StatusCode 200 -ContentType 'application/json' -Body $json
            } else {
                Write-HttpResponse -Response $res -StatusCode 404 -ContentType 'application/json' -Body '{"error":"Not found"}'
            }
        } catch {
            $errJson = ConvertTo-Json -InputObject @{ error = $_.Exception.Message } -Compress
            Write-HttpResponse -Response $res -StatusCode 500 -ContentType 'application/json' -Body $errJson
        }
    }
} finally {
    $listener.Stop()
    $listener.Close()
}
