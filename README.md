# agent-continue

## Why This Exists

When working with AI coding agents (Antigravity, Claude Code, Codex, and similar tools), many follow-up actions are simple local shell commands: running a build script, creating a GitHub release after testing, or switching versions. Starting another full agent turn just to say "yes, run it" wastes time and tokens.

`agent-continue` solves that with a single-letter terminal command: **`c`**. Whenever an agent queues a local command, you simply type `c` in your own shell, review the exact command, press Enter, and it runs immediately with zero agent overhead.

![agent-continue c runner in PowerShell 7](docs/c-preview.png)

## What You Get

- **One-letter execution (`c`):** Inspect and run the latest pending command queued by an agent.
- **Safety confirmation:** Prompts before running, and warns explicitly if a queued command is older than 15 minutes.
- **Multi-select support:** When several commands are queued, pick any subset in order (for example `1 3`).
- **Unified multi-trigger queue:** Tasks are stored as plain JSON files under `%LOCALAPPDATA%\agy-tasks\` so the same task can serve `c`, `idle`, or other custom triggers and gets marked done once completed anywhere.
- **Automatic deduplication:** Re-queuing the same `dedupeKey` (or the same command and working directory) replaces the older entry instead of piling up duplicates.

## Quick Start

1. Clone or download this repository.
2. Add the repository folder to your Windows `PATH` (or create a small wrapper `c.cmd` pointing to `scripts\c.ps1`).
3. Ensure **PowerShell 7 (`pwsh`)** is installed.

## Usage

### Run or inspect queued actions (`c`)

```powershell
c          # Review and run pending 'c' action(s)
c ?        # Preview pending 'c' action(s) without running
c all      # Show all open tasks across all triggers
c clear    # Remove the 'c' trigger from all pending tasks
```

When multiple actions are pending, enter space-, comma-, or semicolon-separated numbers (e.g. `1 2`), `a` to clear all pending `c` actions, or press Enter to cancel.

### Queue or manage tasks (`agent-task.ps1`)

```powershell
pwsh -NoProfile -File scripts\agent-task.ps1 add -Title "Release v1.2.0" -Triggers c -Command "gh release create v1.2.0" -Cwd "C:\path\to\repo" -DedupeKey "release-v1.2.0"
pwsh -NoProfile -File scripts\agent-task.ps1 list
pwsh -NoProfile -File scripts\agent-task.ps1 list -Trigger c
pwsh -NoProfile -File scripts\agent-task.ps1 done release-v1.2.0 -By chat
pwsh -NoProfile -File scripts\agent-task.ps1 clear -Trigger c
```

## Tested On

- **Windows 10** with **PowerShell 7 (`pwsh`)**

## In Testing

- **`back-at-pc` dashboard & auto-popup:** Queue prompts/tasks with `-Triggers back-at-pc` and run `scripts\Install-BackAtPcTask.ps1`. When you unlock your PC or return after being idle (>= 5 min), a local browser dashboard (`http://127.0.0.1:47821/`) opens automatically whenever `back-at-pc` tasks are pending—with the exact message that **Start in AGY** sends (the task `-Prompt`; add one so a fresh session has full context), the optional command, and **Copy**, **Start in AGY**, **Launch all in parallel**, and **Done** buttons.

## License

MIT-style license with an AI Training & TDM Opt-Out for source code (documentation and metadata remain open for discovery). See [LICENSE](LICENSE).

## More Tools

Browse more free, open-source developer and productivity tools at [https://silidev.github.io/](https://silidev.github.io/).
