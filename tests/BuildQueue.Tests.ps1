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

    Test-PublishApkDropBuild
}

function Test-PublishApkDropBuild {
    $buildCommon = 'L:\Dropbox\Prog\antigravity\A-Projects\scripts\build-common.ps1'
    if (-not (Test-Path -LiteralPath $buildCommon)) { return }
    . $buildCommon

    $missingApk = Join-Path $env:TEMP "missing-$([guid]::NewGuid().ToString('N')).apk"
    $result = Publish-ApkDropBuild -ProjectCode 'DIK' -AppLabel 'DictateKeyboard' -ApkPath $missingApk -NoPush -WarningAction SilentlyContinue
    Assert-Equals -TestName 'Test-PublishApkDrop_MissingApkReturnsFalse' -Expected $false -Actual $result
}
