Set-StrictMode -Version Latest

function Test-HeavyBuildProcessRunning {
    param([object[]]$Processes = $null)

    $list = if ($null -ne $Processes) {
        @($Processes)
    } else {
        @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -match '^(cargo|rustc|msbuild|cl|link|lld-link|ninja|cmake|clang|gcc|g\+\+|java)\.exe$'
        })
    }

    $directTools = @(
        'cargo.exe', 'rustc.exe', 'msbuild.exe', 'cl.exe', 'link.exe',
        'lld-link.exe', 'ninja.exe', 'cmake.exe', 'clang.exe', 'gcc.exe', 'g++.exe'
    )

    foreach ($proc in $list) {
        $name = [string]$proc.Name
        if (-not $name) { continue }
        $lower = $name.ToLowerInvariant()
        if ($directTools -contains $lower) {
            return $true
        }
        if ($lower -eq 'java.exe') {
            $cmd = [string]$proc.CommandLine
            if ($cmd -match 'org\.gradle\.launcher\.GradleMain|org\.gradle\.wrapper\.GradleWrapperMain') {
                return $true
            }
        }
    }

    return $false
}

function Select-NextBuildQueueTask {
    param([object[]]$Tasks = @())

    foreach ($task in @($Tasks)) {
        if ($null -eq $task) { continue }
        if (-not [string]::IsNullOrWhiteSpace([string]$task.Command)) {
            return $task
        }
    }

    return $null
}

function Start-AgyBuildQueueDrain {
    $vbsPath = Join-Path $env:LOCALAPPDATA 'agy-tasks\Run-BuildQueue-Hidden.vbs'
    if (-not (Test-Path -LiteralPath $vbsPath)) { return $false }

    $wscriptPath = Join-Path $env:WINDIR 'System32\wscript.exe'
    if (-not (Test-Path -LiteralPath $wscriptPath)) { return $false }

    Start-Process -FilePath $wscriptPath -ArgumentList "`"$vbsPath`"" -WindowStyle Hidden | Out-Null
    return $true
}

Export-ModuleMember -Function @(
    'Test-HeavyBuildProcessRunning',
    'Select-NextBuildQueueTask',
    'Start-AgyBuildQueueDrain'
)
