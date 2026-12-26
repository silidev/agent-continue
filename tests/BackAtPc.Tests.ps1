function Test-BackAtPcDecision {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'scripts\BackAtPcCore.psm1') -Force

    $now = [datetime]::new(2026, 12, 25, 13, 0, 0, [System.DateTimeKind]::Utc)
    $t1 = [pscustomobject]@{ Id = 'task-1'; Title = 'Task 1' }
    $t2 = [pscustomobject]@{ Id = 'task-2'; Title = 'Task 2' }
    $emptyState = [pscustomobject]@{ wasIdle = $false; lastShownAt = ''; lastTaskSignature = '' }

    # 1. Empty queue never shows and resets wasIdle
    $r1 = Test-ShouldShowBackAtPc -OpenTasks @() -State ([pscustomobject]@{ wasIdle = $true; lastShownAt = ''; lastTaskSignature = '' }) -IdleSeconds 10 -Event 'Tick' -NowUtc $now
    Assert-Equals -TestName 'Test-BackAtPc_EmptyQueue_ShouldShow' -Expected $false -Actual $r1.ShouldShow
    Assert-Equals -TestName 'Test-BackAtPc_EmptyQueue_ResetIdle' -Expected $false -Actual $r1.NextState.wasIdle

    # 2. Active tick without prior idle does not show
    $r2 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $emptyState -IdleSeconds 20 -Event 'Tick' -NowUtc $now
    Assert-Equals -TestName 'Test-BackAtPc_ActiveTick_NoShow' -Expected $false -Actual $r2.ShouldShow
    Assert-Equals -TestName 'Test-BackAtPc_ActiveTick_Reason' -Expected 'active' -Actual $r2.Reason

    # 3. Idle >= 300s arms wasIdle
    $r3 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $emptyState -IdleSeconds 320 -Event 'Tick' -NowUtc $now
    Assert-Equals -TestName 'Test-BackAtPc_IdleArms_NoShow' -Expected $false -Actual $r3.ShouldShow
    Assert-Equals -TestName 'Test-BackAtPc_IdleArms_WasIdle' -Expected $true -Actual $r3.NextState.wasIdle

    # 4. Return from idle (< 90s) shows and resets wasIdle
    $r4 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $r3.NextState -IdleSeconds 12 -Event 'Tick' -NowUtc $now.AddMinutes(6)
    Assert-Equals -TestName 'Test-BackAtPc_ReturnFromIdle_Shows' -Expected $true -Actual $r4.ShouldShow
    Assert-Equals -TestName 'Test-BackAtPc_ReturnFromIdle_ResetIdle' -Expected $false -Actual $r4.NextState.wasIdle

    # 5. Cooldown suppresses repeat for same tasks within 30 min
    $armedAgain = [pscustomobject]@{
        wasIdle           = $true
        lastShownAt       = $r4.NextState.lastShownAt
        lastTaskSignature = $r4.NextState.lastTaskSignature
    }
    $r5 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $armedAgain -IdleSeconds 10 -Event 'Tick' -NowUtc $now.AddMinutes(16)
    Assert-Equals -TestName 'Test-BackAtPc_Cooldown_Suppressed' -Expected $false -Actual $r5.ShouldShow
    Assert-Equals -TestName 'Test-BackAtPc_Cooldown_Reason' -Expected 'cooldown' -Actual $r5.Reason

    # 6. New task breaks cooldown
    $r6 = Test-ShouldShowBackAtPc -OpenTasks @($t1, $t2) -State $armedAgain -IdleSeconds 10 -Event 'Tick' -NowUtc $now.AddMinutes(16)
    Assert-Equals -TestName 'Test-BackAtPc_NewTaskBreaksCooldown' -Expected $true -Actual $r6.ShouldShow

    # 7. Unlock shows immediately and debounces within 2 min
    $r7 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $emptyState -IdleSeconds 0 -Event 'Unlock' -NowUtc $now
    Assert-Equals -TestName 'Test-BackAtPc_Unlock_Shows' -Expected $true -Actual $r7.ShouldShow
    $r8 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $r7.NextState -IdleSeconds 0 -Event 'Unlock' -NowUtc $now.AddSeconds(45)
    Assert-Equals -TestName 'Test-BackAtPc_Unlock_Debounce' -Expected $false -Actual $r8.ShouldShow

    # 8. Manual always shows even within cooldown
    $r9 = Test-ShouldShowBackAtPc -OpenTasks @($t1) -State $r7.NextState -IdleSeconds 0 -Event 'Manual' -NowUtc $now.AddSeconds(10)
    Assert-Equals -TestName 'Test-BackAtPc_Manual_Shows' -Expected $true -Actual $r9.ShouldShow

    # 9. State persistence round-trip works standalone (regression for unexported JsonTaskQueue helpers)
    $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("backatpc-test-" + [guid]::NewGuid().ToString('N'))
    try {
        $toSave = [pscustomobject]@{
            wasIdle           = $true
            lastShownAt       = '2026-12-26T02:00:00.0000000Z'
            lastTaskSignature = 'task-1,task-2'
        }
        Save-BackAtPcState -State $toSave -QueueDir $tmpDir
        $loaded = Get-BackAtPcState -QueueDir $tmpDir
        Assert-Equals -TestName 'Test-BackAtPc_Persist_WasIdle' -Expected $true -Actual $loaded.wasIdle
        Assert-Equals -TestName 'Test-BackAtPc_Persist_LastShownAt' -Expected '2026-12-26T02:00:00.0000000Z' -Actual $loaded.lastShownAt
        Assert-Equals -TestName 'Test-BackAtPc_Persist_Signature' -Expected 'task-1,task-2' -Actual $loaded.lastTaskSignature
    } finally {
        if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force }
    }
}
