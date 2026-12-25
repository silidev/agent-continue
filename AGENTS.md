# AGENTS.md - agent-continue (ACT)

Project code: `ACT`

## Module Map

- `c.cmd`: Thin Windows launcher invoking `scripts/c.ps1` via `pwsh -NoProfile -ExecutionPolicy Bypass`.
- `scripts/c.ps1`: Interactive runner for trigger `c` (`c`, `c ?`, `c all`, `c clear`). Prompts before execution, warns when `AgeMinutes > 15`, supports multi-select via `Resolve-AgyTaskSelection`, marks executed items done before running via `Invoke-AgyTaskCommand`.
- `scripts/agent-task.ps1`: CLI wrapper (`add`, `list`, `done`, `clear`) around `JsonTaskQueue.psm1`.
- `scripts/JsonTaskQueue.psm1`: Single source of truth for the per-task JSON queue (`%LOCALAPPDATA%\agy-tasks\open\` and `done\`), plus `Resolve-AgyCommandShell` and `Invoke-AgyTaskCommand` (auto-routing top-level PowerShell syntax to `pwsh` and standard/wrapped commands to `cmd.exe /d /c`). Exported functions must remain backward-compatible for downstream consumers (e.g. `agyIdleTasks`, build helper scripts).
- `tests/Run-Tests.ps1`: Unit tests for `JsonTaskQueue.psm1` and `Resolve-AgyTaskSelection`.

## Constraints & Quirks

- **PowerShell 5.1 StrictMode compatibility:** Always wrap array returns in `@(...)` before reading `.Count`.
- **Single source of truth:** `scripts/JsonTaskQueue.psm1` is imported by external tools/projects (including `agyIdleTasks` and build scripts). Do NOT rename or remove exported functions without updating all downstream callers.
- **Public repo hygiene:** Keep tracked files, comments, and docs in English and free of personal paths, tokens, or private notes.
- **Runtime queue outside repo:** Task JSON files live in `%LOCALAPPDATA%\agy-tasks\` with 7-day retention in `done\`.

## Verification

- `pwsh -NoProfile -File tests\Run-Tests.ps1`
