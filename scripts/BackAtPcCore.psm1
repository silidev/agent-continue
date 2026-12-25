Set-StrictMode -Version Latest

if (-not ('BackAtPcNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class BackAtPcNative {
    [StructLayout(LayoutKind.Sequential)]
    public struct LASTINPUTINFO {
        public uint cbSize;
        public uint dwTime;
    }

    [DllImport("user32.dll")]
    public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    public static double GetIdleSeconds() {
        LASTINPUTINFO lii = new LASTINPUTINFO();
        lii.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref lii)) { return 0; }
        uint tick = (uint)Environment.TickCount;
        uint elapsedMs = unchecked(tick - lii.dwTime);
        return elapsedMs / 1000.0;
    }
}
'@
}

function Get-UserIdleSeconds {
    return [BackAtPcNative]::GetIdleSeconds()
}

function Get-BackAtPcStatePath {
    param([string]$QueueDir = '')
    $root = Resolve-AgyTasksQueueDir $QueueDir
    return (Join-Path $root 'back-at-pc-state.json')
}

function Get-BackAtPcState {
    param([string]$QueueDir = '')
    $path = Get-BackAtPcStatePath -QueueDir $QueueDir
    $default = [pscustomobject]@{
        wasIdle           = $false
        lastShownAt       = ''
        lastTaskSignature = ''
    }
    if (-not (Test-Path -LiteralPath $path)) { return $default }
    try {
        $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        return [pscustomobject]@{
            wasIdle           = [bool](Get-JsonProp $raw 'wasIdle' $false)
            lastShownAt       = [string](Get-JsonProp $raw 'lastShownAt' '')
            lastTaskSignature = [string](Get-JsonProp $raw 'lastTaskSignature' '')
        }
    } catch {
        return $default
    }
}

function Save-BackAtPcState {
    param(
        [Parameter(Mandatory)]$State,
        [string]$QueueDir = ''
    )
    $path = Get-BackAtPcStatePath -QueueDir $QueueDir
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $obj = [ordered]@{
        wasIdle           = [bool]$State.wasIdle
        lastShownAt       = [string]$State.lastShownAt
        lastTaskSignature = [string]$State.lastTaskSignature
    }
    Write-Utf8NoBom -Path $path -Text ($obj | ConvertTo-Json -Depth 3)
}

function Get-TaskSignature {
    param([object[]]$OpenTasks = @())
    if (@($OpenTasks).Count -eq 0) { return '' }
    return ((@($OpenTasks | ForEach-Object { [string]$_.Id } | Sort-Object)) -join ',')
}

function Test-ShouldShowBackAtPc {
    param(
        [object[]]$OpenTasks = @(),
        [Parameter(Mandatory)]$State,
        [double]$IdleSeconds = 0,
        [ValidateSet('Tick', 'Unlock', 'Manual')][string]$Event = 'Tick',
        [int]$MinIdleSeconds = 300,
        [int]$ActiveThresholdSeconds = 90,
        [int]$CooldownMinutes = 30,
        [datetime]$NowUtc = (Get-Date).ToUniversalTime()
    )

    $next = [pscustomobject]@{
        wasIdle           = [bool]$State.wasIdle
        lastShownAt       = [string]$State.lastShownAt
        lastTaskSignature = [string]$State.lastTaskSignature
    }

    if (@($OpenTasks).Count -eq 0) {
        $next.wasIdle = $false
        return [pscustomobject]@{ ShouldShow = $false; Reason = 'no-tasks'; NextState = $next }
    }

    $sig = Get-TaskSignature -OpenTasks $OpenTasks
    $sameSig = ($sig -eq $next.lastTaskSignature)
    $hasLast = -not [string]::IsNullOrWhiteSpace($next.lastShownAt)
    $elapsedMin = 999999.0
    if ($hasLast) {
        $parsedDto = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse($next.lastShownAt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$parsedDto)) {
            $elapsedMin = ($NowUtc - $parsedDto.UtcDateTime).TotalMinutes
        }
    }

    if ($Event -eq 'Manual') {
        $next.wasIdle = $false
        $next.lastShownAt = $NowUtc.ToString('o')
        $next.lastTaskSignature = $sig
        return [pscustomobject]@{ ShouldShow = $true; Reason = 'manual'; NextState = $next }
    }

    if ($Event -eq 'Unlock') {
        if ($sameSig -and $elapsedMin -lt 2.0) {
            return [pscustomobject]@{ ShouldShow = $false; Reason = 'unlock-debounce'; NextState = $next }
        }
        $next.wasIdle = $false
        $next.lastShownAt = $NowUtc.ToString('o')
        $next.lastTaskSignature = $sig
        return [pscustomobject]@{ ShouldShow = $true; Reason = 'unlock'; NextState = $next }
    }

    if ($IdleSeconds -ge $MinIdleSeconds) {
        $next.wasIdle = $true
        return [pscustomobject]@{ ShouldShow = $false; Reason = 'idle-armed'; NextState = $next }
    }

    if ($State.wasIdle -and $IdleSeconds -lt $ActiveThresholdSeconds) {
        $next.wasIdle = $false
        if ($sameSig -and $elapsedMin -lt $CooldownMinutes) {
            return [pscustomobject]@{ ShouldShow = $false; Reason = 'cooldown'; NextState = $next }
        }
        $next.lastShownAt = $NowUtc.ToString('o')
        $next.lastTaskSignature = $sig
        return [pscustomobject]@{ ShouldShow = $true; Reason = 'returned-from-idle'; NextState = $next }
    }

    return [pscustomobject]@{ ShouldShow = $false; Reason = 'active'; NextState = $next }
}

Export-ModuleMember -Function @(
    'Get-UserIdleSeconds',
    'Get-BackAtPcStatePath',
    'Get-BackAtPcState',
    'Save-BackAtPcState',
    'Get-TaskSignature',
    'Test-ShouldShowBackAtPc'
)
