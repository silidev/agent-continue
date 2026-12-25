Set-StrictMode -Version Latest

Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\BuildQueueCore.psm1') -Force

function Test-BuildQueue {
    Assert-Equals -TestName 'Test-BuildQueue_Empty' -Expected $false -Actual (Test-HeavyBuildProcessRunning -Processes @())

    $idleDaemons = @(
        [pscustomobject]@{ Name = 'java.exe'; CommandLine = '"D:\jbr\bin\java.exe" -Xmx6144m org.gradle.launcher.daemon.bootstrap.GradleDaemon 9.4.1' },
        [pscustomobject]@{ Name = 'java.exe'; CommandLine = '"D:\jbr\bin\java.exe" org.jetbrains.kotlin.daemon.KotlinCompileDaemon' }
    )
    Assert-Equals -TestName 'Test-BuildQueue_IdleDaemonsIgnored' -Expected $false -Actual (Test-HeavyBuildProcessRunning -Processes $idleDaemons)

    $cargoRunning = @(
        [pscustomobject]@{ Name = 'cargo.exe'; CommandLine = 'cargo.exe build --release' }
    )
    Assert-Equals -TestName 'Test-BuildQueue_CargoDetected' -Expected $true -Actual (Test-HeavyBuildProcessRunning -Processes $cargoRunning)

    $rustcRunning = @(
        [pscustomobject]@{ Name = 'rustc.exe'; CommandLine = 'rustc.exe @argfile' }
    )
    Assert-Equals -TestName 'Test-BuildQueue_RustcDetected' -Expected $true -Actual (Test-HeavyBuildProcessRunning -Processes $rustcRunning)

    $gradleMainRunning = @(
        [pscustomobject]@{ Name = 'java.exe'; CommandLine = '"D:\jbr\bin\java.exe" org.gradle.wrapper.GradleWrapperMain :app:assembleDebug' }
    )
    Assert-Equals -TestName 'Test-BuildQueue_GradleLauncherDetected' -Expected $true -Actual (Test-HeavyBuildProcessRunning -Processes $gradleMainRunning)

    $tasks = @(
        [pscustomobject]@{ Id = '1'; Command = '' },
        [pscustomobject]@{ Id = '2'; Command = 'pwsh -File build.ps1' },
        [pscustomobject]@{ Id = '3'; Command = 'pwsh -File other.ps1' }
    )
    $next = Select-NextBuildQueueTask -Tasks $tasks
    Assert-Equals -TestName 'Test-BuildQueue_SelectNextSkipsEmpty' -Expected '2' -Actual $next.Id
    Assert-Equals -TestName 'Test-BuildQueue_SelectNextEmpty' -Expected $null -Actual (Select-NextBuildQueueTask -Tasks @())

    Test-AdbTodoMerge
}

function Test-AdbTodoMerge {
    $buildCommon = 'L:\Dropbox\Prog\antigravity\A-Projects\scripts\build-common.ps1'
    if (-not (Test-Path -LiteralPath $buildCommon)) { return }
    . $buildCommon

    $qDir = Join-Path $env:TEMP "agy-adb-todo-test-$([guid]::NewGuid().ToString('N'))"
    try {
        $dikApk = 'D:\helge\Prog\DictateKeyboard\DictateKeyboard\app\build\outputs\apk\debug\app-debug.apk'
        $myrApk = 'D:\helge\Prog\MyReminders\app\build\outputs\apk\debug\app-debug.apk'

        Add-AdbTodoInstall -ProjectCode 'DIK' -ApkPath $dikApk -UseUserZero -QueueDir $qDir
        $c1 = @(Get-AgyOpenTasks -QueueDir $qDir -Trigger 'c' | Where-Object { $_.DedupeKey -eq 'adb-todo' })
        $b1 = @(Get-AgyOpenTasks -QueueDir $qDir -Trigger 'back-at-pc' | Where-Object { $_.DedupeKey -eq 'adb-todo-link' })
        Assert-Equals -TestName 'Test-AdbTodo_SingleTitle' -Expected 'ADB To Do: DIK installieren' -Actual $c1[0].Title
        Assert-Equals -TestName 'Test-AdbTodo_BackAtPcLink' -Expected 'ADB To Do: DIK installieren (via c)' -Actual $b1[0].Title

        Add-AdbTodoInstall -ProjectCode 'MYR' -ApkPath $myrApk -UseUserZero -QueueDir $qDir
        $c2 = @(Get-AgyOpenTasks -QueueDir $qDir -Trigger 'c' | Where-Object { $_.DedupeKey -eq 'adb-todo' })
        Assert-Equals -TestName 'Test-AdbTodo_MergedTitle' -Expected 'ADB To Do: DIK & MYR installieren' -Actual $c2[0].Title
        Assert-Equals -TestName 'Test-AdbTodo_ContainsDik' -Expected $true -Actual ($c2[0].Command.Contains($dikApk))
        Assert-Equals -TestName 'Test-AdbTodo_ContainsMyr' -Expected $true -Actual ($c2[0].Command.Contains($myrApk))

        Add-AdbTodoInstall -ProjectCode 'DIK' -ApkPath $dikApk -UseUserZero -QueueDir $qDir
        $c3 = @(Get-AgyOpenTasks -QueueDir $qDir -Trigger 'c' | Where-Object { $_.DedupeKey -eq 'adb-todo' })
        Assert-Equals -TestName 'Test-AdbTodo_IdempotentTitle' -Expected 'ADB To Do: DIK & MYR installieren' -Actual $c3[0].Title
        Assert-Equals -TestName 'Test-AdbTodo_IdempotentSegs' -Expected 2 -Actual (@($c3[0].Command -split ';')).Count
    } finally {
        Remove-Item -LiteralPath $qDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
