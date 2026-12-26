# AGENTS.md - agent-continue (ACT)

Project code: `ACT`

## Module Map

- `c.cmd`: Thin Windows launcher invoking `scripts/c.ps1` via `pwsh -NoProfile -ExecutionPolicy Bypass`.
- `scripts/c.ps1`: Interactive runner for trigger `c` (`c`, `c ?`, `c all`, `c clear`). Prompts before execution, warns when `AgeMinutes > 15`, supports multi-select via `Resolve-AgyTaskSelection`, marks executed items done before running via `Invoke-AgyTaskCommand`.
- `scripts/agent-task.ps1`: CLI wrapper (`add`, `list`, `done`, `clear`) around `JsonTaskQueue.psm1`.
- `scripts/JsonTaskQueue.psm1`: Single source of truth for the per-task JSON queue (`%LOCALAPPDATA%\agy-tasks\open\` and `done\`), plus `Resolve-AgyCommandShell` and `Invoke-AgyTaskCommand` (auto-routing top-level PowerShell syntax to `pwsh` and standard/wrapped commands to `cmd.exe /d /c`). Exported functions must remain backward-compatible for downstream consumers (e.g. `agyIdleTasks`, build helper scripts).
- `scripts/BackAtPcCore.psm1`: Win32 `GetLastInputInfo` idle sensor, `back-at-pc-state.json` persistence, and pure `Test-ShouldShowBackAtPc` decision logic (handles `Tick`, `Unlock`, and `Manual` events with 5-min idle arming and 30-min cooldown).
- `scripts/Start-BackAtPcUi.ps1` + `scripts/BackAtPcUi.html`: Single-instance local `HttpListener` dashboard on `127.0.0.1:47821` for `back-at-pc` tasks (copy, single launch, parallel `Launch all` via `agy --print`, and `Done`). The message sent is `Get-AgyLaunchText` (`JsonTaskQueue.psm1`: `Prompt`, else generic fallback from Title/Cwd/Command); `/api/tasks` returns it as `LaunchText` and each card shows it (plus the Command separately). `agent-task add -Triggers back-at-pc` warns when `-Prompt` is missing, auto-exits after 30 min idle.
- `scripts/Invoke-BackAtPcCheck.ps1` + `scripts/Install-BackAtPcTask.ps1`: Watcher script and Windows Scheduled Task installer (`\AgyBackAtPc` 1-min tick + `\AgyBackAtPc-Unlock` session unlock trigger via `%LOCALAPPDATA%\agy-tasks\Run-BackAtPc-Hidden.vbs`).
- `scripts/BuildQueueCore.psm1` + `scripts/Invoke-BuildQueue.ps1` + `scripts/Install-BuildQueueTask.ps1`: Sequential `build` trigger queue drainer (`\AgyBuildQueue` 1-min tick + immediate trigger on `agent-task add` and `build-common.ps1` completion via `%LOCALAPPDATA%\agy-tasks\Run-BuildQueue-Hidden.vbs`). Checks `Test-HeavyBuildProcessRunning` (ignores idle Gradle/Kotlin daemons) and runs oldest queued `build` command under `Global\AgyBuildQueue_RunMutex`.
- `tests/Run-Tests.ps1`: Unit tests for `JsonTaskQueue.psm1`, `Resolve-AgyTaskSelection`, `BackAtPcCore.psm1` (`tests/BackAtPc.Tests.ps1`), and `BuildQueueCore.psm1` (`tests/BuildQueue.Tests.ps1`).

## Constraints & Quirks

- **PowerShell 5.1 StrictMode compatibility:** Always wrap array returns in `@(...)` before reading `.Count`.
- **Single source of truth:** `scripts/JsonTaskQueue.psm1` is imported by external tools/projects (including `agyIdleTasks` and build scripts). Do NOT rename or remove exported functions without updating all downstream callers.
- **Public repo hygiene:** Keep tracked files, comments, and docs in English and free of personal paths, tokens, or private notes.
- **Runtime queue outside repo:** Task JSON files live in `%LOCALAPPDATA%\agy-tasks\` with 7-day retention in `done\`.

## Verification

- `pwsh -NoProfile -File tests\Run-Tests.ps1`
