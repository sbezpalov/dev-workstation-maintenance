# Dev Workstation Maintenance

[![Version](https://img.shields.io/badge/version-1.7.2-blue.svg)](VERSION)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

**English** · [Русский](README.ru.md)

Automated developer workstation maintenance for **Windows 11**.

Community docs: [CONTRIBUTING](CONTRIBUTING.md) · [SECURITY](SECURITY.md) · [CHANGELOG](CHANGELOG.md)

The script updates tools via `winget`, maintains **Python/pip** and **npm** ecosystems, optionally installs **OpenClaw** and configures **OpenRouter**, and cleans disk caches and temp files. The main maintenance flow runs on **cmd.exe**; disk cleanup uses **PowerShell 5+** (built into Windows).

Python is required for IDEs and AI tools (Cursor, Antigravity, Claude Code, ChatGPT desktop, Codex CLI, Perplexity, MCP servers, VS Code extensions). Detection uses **Python Install Manager** (`py`) and ignores the Store stub under `WindowsApps`.

Script UI is localized: **English** (default) and **Russian** (`en` / `ru`). Optional `auto` follows the Windows UI language.

Current project version: **1.7.2** (see [`VERSION`](VERSION); also `VERSION` in `config/project.ini`).

License: **MIT** — see [LICENSE](LICENSE).

## Features

### Maintenance (`maintain-dev-workstation.cmd`)

- [Repository and local tool audit](#repository-and-local-tool-audit) via `--audit`, with optional ECC documentation checks
- [Private developer profile](#private-developer-profile) to plan a new installation and track changes on an existing computer
- Sequential `winget` package processing (avoids MSI lock contention)
- Default install scope is **machine-wide** (`--scope machine`, all users); see `WINGET_SCOPE` in `config/project.ini`
- Three modes in `packages.list`: `upgrade` / `install` / `ensure` (does not duplicate external Python/PHP installs)
- pip upgrade for outdated packages + `pip check` (via `py -3` or a real `python`)
- npm self-update and global package update + `npm doctor`
- Health checks: Python, pip, Node, npm, Git, Go, PHP, PowerShell, gh, VS Code, OpenClaw
- Optional AI workstation suite via verified WinGet IDs: Cursor, Codex, Kimi, Claude, Antigravity, Devin, GitHub Copilot CLI, Windsurf, OpenCode, Aide, and Perplexity
- Gemini CLI and DeepSeek Harness via their official scoped npm packages (`@google/gemini-cli`, `@deepseek-ai/dsh`)
- Optional: OpenClaw (official `install.ps1` or npm)
- Optional: OpenRouter (API key, env vars, CLI)
- Logs under `/logs/`, ignored by default
- Monthly run via `schtasks`

### Disk cleanup (`clean_disk.cmd` / `clean_disk.ps1`)

- Modular system-drive cleanup for **all profiles** under `C:\Users\*`
- Three tiers: `safe` → `developer` → `aggressive` (each includes the previous)
- GPU caches: NVIDIA (DXCache, GLCache), AMD (DxCache, DxcCache, VkCache, GLCache, OglpCache), Windows D3DSCache
- Dev tool caches: pip, npm, Go, Cursor, VS Code, WinGet, NuGet, Gradle, Cargo, pnpm, Yarn
- Optional: Windows Disk Cleanup (`cleanmgr`), Recycle Bin empty
- `-DryRun` mode, log under `logs/`
- Requests administrator rights (UAC) to clean all profiles

### Localization (i18n)

- Languages: `en` (default), `ru`, `auto` (follow Windows UI language)
- Default setting: `LANGUAGE=en` in `config/project.ini`
- CLI override: `--language en|ru|auto` (CMD) or `-Language en|ru|auto` (PowerShell)
- Localized user-facing messages: maintenance, OpenClaw, OpenRouter, optional apps, disk cleanup, scheduler

## Requirements

- Windows 11 (or Windows 10 with [App Installer](https://apps.microsoft.com/detail/9NBLGGH4NNS1))
- For the audit, PowerShell 5.1+ and Git on PATH. The documentation check also needs Python 3 and the installed ECC `docs-governance` skill
- For package updates, `winget` on PATH
- For `WINGET_SCOPE=machine` (default): run **as Administrator** — otherwise some packages fall back without `--scope`
- For the pip block: Python via `py` (Install Manager) or a real `python` on PATH (not the Store stub); if missing, `ensure` installs `Python.Python.3.14`
- For the npm block: Node.js
- For OpenClaw installer and disk cleanup: PowerShell 5+ (built into Windows)
- To clean all profiles: administrator rights

## Quick start

```cmd
git clone https://github.com/sbezpalov/dev-workstation-maintenance.git
cd dev-workstation-maintenance

:: Check sibling repositories and local tools
maintain-dev-workstation.cmd --audit

:: Preview without changes
maintain-dev-workstation.cmd --dry-run

:: Full maintenance
maintain-dev-workstation.cmd

:: Disk cleanup (dry-run, tier from config\cleanup.ini)
clean_disk.cmd -DryRun
```

## Usage

### Maintenance

```cmd
maintain-dev-workstation.cmd [options]
```

| Flag | Description |
|------|-------------|
| `--dry-run` | Show plan without applying changes |
| `--audit` | Only check local repositories and tools |
| `--profile ACTION` | Save, show, check or update the private developer inventory |
| `--fetch` | Refresh the tracked remote branch before comparing commits |
| `--check-remotes` | Check every configured remote and compare local branches and tracking refs with the server |
| `--check-tools` | Check versions, run known CLI probes and validate skill metadata |
| `--root DIR` | Select one checkout or a projects directory for the audit or profile scan |
| `--docs` | Include the full deterministic ECC documentation audit |
| `--json` | Print the audit or profile result as JSON |
| `--strict` | Return 1 for audit warnings as well as errors |
| `--skip-winget` | Skip winget updates |
| `--skip-pip` | Skip pip upgrade / check |
| `--skip-npm` | Skip npm update / doctor |
| `--with-cursor` | Install / upgrade Cursor IDE |
| `--with-antigravity` | Install / upgrade Antigravity IDE |
| `--with-antigravity-cli` | Install / upgrade Antigravity CLI |
| `--with-antigravity-ide` | Install / upgrade Antigravity IDE |
| `--with-claude` | Install / upgrade Claude (desktop) |
| `--with-claude-code` | Install / upgrade Claude Code CLI |
| `--with-chatgpt` | Install / upgrade Codex desktop (ChatGPT package) |
| `--with-codex-cli` | Install / upgrade Codex CLI (separate terminal agent) |
| `--with-codex` | Install / upgrade Codex desktop and Codex CLI |
| `--with-kimi` | Install / upgrade Kimi Code desktop and CLI |
| `--with-gemini-cli` | Install / upgrade Gemini CLI from the official npm package |
| `--with-deepseek-harness` | Install / upgrade DeepSeek Harness (`dsh`) |
| `--with-devin` | Install / upgrade Devin desktop and CLI |
| `--with-copilot-cli` | Install / upgrade GitHub Copilot CLI |
| `--with-windsurf` | Install / upgrade Windsurf IDE |
| `--with-opencode` | Install / upgrade OpenCode desktop and CLI |
| `--with-aide` | Install / upgrade Aide IDE |
| `--with-perplexity` | Install / upgrade Perplexity |
| `--with-perplexity-comet` | Install / upgrade Perplexity Comet |
| `--with-ai-apps` | All optional AI apps above |
| `--with-openclaw` | Install OpenClaw |
| `--openclaw-onboard` | Full OpenClaw install with onboarding |
| `--openclaw-npm` | OpenClaw via npm instead of install.ps1 |
| `--with-openrouter` | Configure OpenRouter + CLI |
| `--openrouter-key KEY` | OpenRouter API key (`sk-or-v1-...`) |
| `--language en\|ru\|auto` | UI language (default: `en`) |
| `--scope machine\|user\|auto` | winget scope: machine / user / let winget decide (default: `machine`) |
| `--help` | Show help |

### Repository and local tool audit

Run `--audit` as a regular user. It uses local data by default, skips package installation and cleanup, and creates no maintenance log. Package installation and update options cannot be combined with this mode.

```cmd
maintain-dev-workstation.cmd --audit --root .
maintain-dev-workstation.cmd --audit --root "D:\My projects" --docs
maintain-dev-workstation.cmd --audit --root . --check-remotes
maintain-dev-workstation.cmd --audit --fetch --check-remotes --check-tools --dry-run
maintain-dev-workstation.cmd --audit --fetch --check-remotes --check-tools --docs --strict --json > "%TEMP%\workspace-audit.json"
```

The default root is the parent of this tool's directory. A root containing `.git` selects that checkout alone. Otherwise the audit checks immediate subdirectories with a `.git` file or directory, including linked worktrees. It lists skipped child links and junctions in `skippedDirectories`. An empty selection returns 1.

- **Git.** The `+N -M` values show commits ahead of and behind the local upstream reference as of the last sync. Behind is a warning. Conflicts and inaccessible repositories are errors. Local changes, no upstream, and a missing README are informational. Submodule changes are excluded. If tracked files have a `filter` attribute, the audit skips `git status`, reports a warning and leaves `dirty` as `null`.
- **Tools.** By default the audit checks PATH, targets of simple CMD wrappers and `SKILL.md` files in the user's `.agents` and `.codex` skill directories. Git and Python are built in.
- **Documentation.** With `--docs`, provide `python` or `python3` on PATH and a trusted `docs-governance/scripts/audit-docs.py` in the user's skill directories. ECC runs with `--scope full` and applies its own workspace profile. INFO messages about optional documents do not count as issues. Warnings and integrity errors are grouped by section. A crash, skipped check or timeout returns 1. Run the installed ECC script with the affected project's `--root` for details. Review the content separately for semantic accuracy.

JSON schema version 1 includes `toolVersion`, `startedAtUtc`, and one entry per item in `tools` and `repositories`. The `summary` fields `dirty`, `ahead`, `behind` and `conflicts` count repositories. The `warnings` and `errors` fields count affected items at their highest severity. The `docsWarnings` and `docsErrors` fields count individual ECC findings, and `docsChecked` counts completed ECC checks. The `exitCode` field matches the process status. Review the local path, project and branch names before sharing a report.

#### Refreshing branch information

`--fetch` contacts only the remote branch tracked by the current branch. Git downloads objects and refreshes the matching ref under `refs/remotes`. It skips merges, branch switches, tags, pruning and writes to `FETCH_HEAD`. Local commits, the index, working files and submodules remain intact. Each fetch has a 60-second timeout.

Branches without a remote upstream are skipped with a warning. A failed fetch sets `git.fetch`, supplies a category in `git.fetchReason` when available and leaves `ahead` and `behind` as `null`. The remaining repositories are still checked. The summary counts `fetched`, `fetchFailed` and `fetchSkipped`. Configure Git authentication in advance. The audit never prompts for passwords.

#### Checking all remotes and branches

`--check-remotes` runs [a read-only check](lib/audit-remotes.ps1) for every remote, including ones no local branch uses. Git queries the first effective fetch URL with `git ls-remote --symref` and a 60-second timeout. The check compares branch names and full commit IDs. It never probes write access. The report flags separate push destinations without contacting them. Combine with `--fetch` to refresh the current upstream first. Other tracking refs remain untouched.

| Result in `git.remoteCheck.remotes[]` | What to check |
|---|---|
| `failed` or `timeout` in `status` | Check `reason` when present. A redirect, authentication failure or inaccessible secondary remote fails the audit. An unavailable server has a null branch count |
| `changed` | The tracking ref and server point to different commits. Review both histories before updating |
| `missing` or `stale` | A configured tracking ref is missing locally, or a cached branch was absent from the server response. Verify permissions before pruning |
| `headMismatch`, `duplicateOf` or multiple fetch URLs | Review the cached default branch and effective remote configuration |
| `excluded` | Number of branches intentionally outside the fetch refspec. Exact, wildcard and negative branch patterns are supported when the mapping preserves names. An unsupported mapping gives a `mapping` warning |

Differences, duplicate addresses and missing remotes are warnings. Use `--strict` to fail on warnings. The console lists up to five names per difference type. JSON includes the full lists, per-branch results in `git.remoteCheck.branches[]` and totals in `summary.remoteChecks`.

The branch comparison uses the advertised upstream tip. If the required commit is unavailable locally, counts stay null. A local branch without an upstream is `contained` when its history is confirmed in an advertised branch, otherwise `untracked`. Both are informational. The top-level `summary.ahead` and `summary.behind` still count repositories by current branch.

#### Checking tools

`--check-tools` runs short [built-in probes](lib/audit-probes.ps1). Each [tool list](config/audit-tools.list) row defines requirement, type, name and an optional minimum version, such as `optional|command|node|22.0.0` or `required|skill|repo-tidy`. Use two to four numeric components. List entries cannot supply executable arguments. The audit does not query online package registries.

| Item | Check |
|---|---|
| Known CLI | Exit code and expected version or help output. Some wrappers use installed package metadata for the version |
| Impeccable on Windows | CLI version and engine checksum against the local manifest, without downloads |
| Ghidra | Launch files, application version and Java compatibility without starting the GUI |
| Skill | Name, description and nonempty `SKILL.md` body, without executing instructions |

Tool `status` in JSON records availability, while `check.status` records probe results. When a tool does not declare a version, `check.revision` can contain a shortened file SHA-256. A fingerprint cannot satisfy a minimum version. Missing tools, failed checks, outdated versions and unsupported probes count as errors for `required` entries and warnings for `optional` entries. See `probesPassed`, `probesFailed`, `probesSkipped` and `versions` in the summary.

`--dry-run` previews `--fetch`, `--check-remotes` and `--check-tools` without contacting remotes or running tool probes. Local Git checks and explicitly requested ECC checks still run. For a custom list, run the [PowerShell entry point](audit-workspace.ps1) directly.

```powershell
./audit-workspace.ps1 -Root . -ToolsFile ./config/audit-tools.list -Fetch -CheckRemotes -CheckTools -Docs -Strict -Json
```

### Private developer profile

Run this mode as a regular user. The default workspace is the parent of the toolkit, just like `--audit`. Choose the same `--root` for later comparisons.

```cmd
maintain-dev-workstation.cmd --profile save --dry-run
maintain-dev-workstation.cmd --profile save
maintain-dev-workstation.cmd --profile show
maintain-dev-workstation.cmd --profile check
maintain-dev-workstation.cmd --profile update
```

| Action | Result |
|---|---|
| `save` | Create `developer-profile.json` once. An existing profile is protected |
| `show` | List the saved inventory offline. Add `--json` for the data in `profile.entries` |
| `check` | Compare with the current machine. `missing` items need restoring, `changed` shows both versions and `added` identifies additions. JSON includes `differences` with `expected` and `current` values |
| `update` | Accept the current inventory after review. Keep the last different version as `developer-profile.previous.json`. A failed scan leaves the original intact |

On Windows the files live under `%USERPROFILE%\AppData\Local\dev-workstation-maintenance`. The [PowerShell entry point](developer-profile.ps1) also accepts `-ProfileDirectory` with an absolute local path outside Git. On other platforms it defaults to `~/.local/share/dev-workstation-maintenance`. Protect these files as personal data. The [security policy](SECURITY.md#private-developer-profile) covers what stays local.

On another computer, copy the private folder separately, run `--profile check --root "D:\Projects"` against an existing directory and restore the missing items from trusted sources. Recheck before updating the profile. Package IDs are installation hints. A `github:owner/project` hint identifies a simple GitHub origin. Resolve `manual` sources yourself and back up local-only Git history separately.

The [scanner](lib/profile-inventory.ps1) records branches and commits, configured tools, local launchers, selected desktop apps, installed skills by host, editor extensions, explicit Python packages, global npm packages, configured MCP names and enabled Codex plugins. It uses versions or fingerprints where available. It scans known directories and formats, so an unrecognized installation may be absent.

`save`, `check` and `update` use the fixed tool probes from `--check-tools`. Use a trusted PATH. Add `--dry-run` to `save` or `update` to count entries without probes or writes. The profile mode never installs packages, fetches Git data, removes files from projects or starts maintenance. Exit code 1 from `check` means the inventory differs. Code 2 signals an invalid request or an incomplete operation.

For extra sources, keep an optional `developer-profile.sources.json` beside the profile. Set `developerProfileSources` to `1`. Each additional field is an optional JSON object. If a configured directory is missing, `check` lists the items to restore. Create the directory or adjust the settings before saving or updating.

| Field | Key and value example |
|---|---|
| `roots` | `extras` → `Projects/extra`, a directory relative to the user home using forward slashes |
| `refs` | `extras` → `refs/snapshots/`, a local ref prefix to record in that extra workspace |
| `commands` | `demo-cli` → `repo:demo`, a PATH command with a provider hint. Supported prefixes are `winget`, `npm`, `pip`, `repo`, `local` and `manual` |

### Disk cleanup

```cmd
clean_disk.cmd [options]
```

| Parameter | Description |
|-----------|-------------|
| `-DryRun` / `--dry-run` | Show plan without deleting |
| `-Tier` / `--tier safe\|developer\|aggressive` | Cleanup tier (overrides `config\cleanup.ini`) |
| `-Language` / `--language en\|ru\|auto` | UI language |
| `--pause` | Keep the CMD window open after cleanup finishes |
| `--help` / `-h` / `/?` | Show help without running cleanup |

Cleanup tiers:

| Tier | What is removed |
|------|-----------------|
| `safe` | Temp, GPU shader caches (NVIDIA / AMD / Windows), `*.tmp` / `*.dmp` in profile roots |
| `developer` | + pip, npm, Go, IDE (Cursor, VS Code), WinGet, Internet / Web cache |
| `aggressive` | + NuGet, Gradle, Cargo, pnpm, Yarn (will re-download on next use) |

### OpenClaw

```cmd
install-openclaw.cmd [--quick|--no-onboard] [--language en|ru|auto]
```

| Flag | Description |
|------|-------------|
| `--quick` | Install without interactive onboarding |
| `--no-onboard` | Alias for `--quick` |
| `--language en\|ru\|auto` | Message language |
| `--help` | Show help without installing |

### Examples

```cmd
:: Dev tools only
maintain-dev-workstation.cmd

:: Russian UI
maintain-dev-workstation.cmd --language ru --dry-run

:: AI IDE and desktop apps (no OpenClaw)
maintain-dev-workstation.cmd --with-cursor --with-claude-code --with-perplexity

:: Complete AI workstation suite from optional-apps.list + optional-cli.list
maintain-dev-workstation.cmd --with-ai-apps

:: A focused multi-surface setup
maintain-dev-workstation.cmd --with-codex --with-kimi --with-gemini-cli --with-copilot-cli

:: DeepSeek Harness CLI/web runtime
maintain-dev-workstation.cmd --with-deepseek-harness

:: OpenClaw + OpenRouter
maintain-dev-workstation.cmd --with-openclaw --with-openrouter --openrouter-key sk-or-v1-XXX

:: Official OpenClaw installer separately
install-openclaw.cmd
install-openclaw.cmd --quick

:: Disk cleanup: aggressive tier, dry-run
clean_disk.cmd -DryRun -Tier aggressive

:: Cleanup with Russian UI
clean_disk.cmd --language ru -DryRun
```

## Configuration

### `config/project.ini`

Project-wide settings:

```ini
# UI language: en | ru | auto  (default: en)
LANGUAGE=en

# SemVer (also in root VERSION file)
VERSION=1.7.2

# winget: machine | user | auto
# machine = all users on this computer (default; usually needs Administrator)
WINGET_SCOPE=machine
```

### `config/packages.list`

winget package list. Format: `ACTION|WINGET_ID|DISPLAY_NAME[|PROBE]`

Current base stack:

```
upgrade|OpenJS.NodeJS.LTS|Node.js LTS
ensure|Python.Python.3.14|Python 3.14|py
upgrade|Microsoft.PowerShell|PowerShell 7
install|GoLang.Go|Go
upgrade|Microsoft.VisualStudioCode|Visual Studio Code
ensure|PHP.PHP.NTS.8.5|PHP 8.5 NTS|php
upgrade|Git.Git|Git
upgrade|GitHub.cli|GitHub CLI
```

| ACTION | Behavior |
|--------|----------|
| `upgrade` | `winget upgrade` (package expected from winget) |
| `install` | `winget install` (if not present) |
| `ensure` | if `PROBE` is on PATH and works — skip (externally managed); otherwise `winget install` |

**Why `ensure`:** Python is often installed via **Python Install Manager** (`py`), PHP manually (`C:\Program Files\PHP\...`). The script does not place a second copy next to a working install.

### `config/optional.ini`

```ini
# CLI agents
INSTALL_OPENCLAW=0
INSTALL_OPENROUTER=0
OPENCLAW_ONBOARD=0
OPENCLAW_INSTALL_METHOD=installer
OPENROUTER_CLI_PACKAGE=@openrouter/cli

# AI desktop / IDE (winget)
INSTALL_CURSOR=0
INSTALL_ANTIGRAVITY=0
INSTALL_ANTIGRAVITY_CLI=0
INSTALL_ANTIGRAVITY_IDE=0
INSTALL_CLAUDE_DESKTOP=0
INSTALL_CLAUDE_CODE=0
INSTALL_CHATGPT=0
INSTALL_CODEX_CLI=0
INSTALL_KIMI_DESKTOP=0
INSTALL_KIMI_CLI=0
INSTALL_DEVIN_DESKTOP=0
INSTALL_DEVIN_CLI=0
INSTALL_COPILOT_CLI=0
INSTALL_WINDSURF=0
INSTALL_OPENCODE_DESKTOP=0
INSTALL_OPENCODE_CLI=0
INSTALL_AIDE=0
INSTALL_GEMINI_CLI=0
INSTALL_DEEPSEEK_HARNESS=0
INSTALL_PERPLEXITY=0
INSTALL_PERPLEXITY_COMET=0
```

### `config/optional-apps.list`

AI desktop / IDE apps for winget. Format: `FLAG|WINGET_ID|DISPLAY_NAME|CLI_TOOL|CLI_CMD`

```
INSTALL_CURSOR|Anysphere.Cursor|Cursor|cursor|cursor --version
INSTALL_CLAUDE_CODE|Anthropic.ClaudeCode|Claude Code|claude|claude --version
INSTALL_CHATGPT|OpenAI.ChatGPT|Codex desktop (ChatGPT)||
INSTALL_CODEX_CLI|OpenAI.Codex|Codex CLI|codex|codex --version
```

> **ChatGPT vs Codex:** the `OpenAI.ChatGPT` package supplies the OpenAI desktop surface that includes Codex. **Codex CLI** remains a separate package (`--with-codex-cli`).

Flags from `optional.ini` or CLI (`--with-cursor`, `--with-chatgpt`, `--with-codex-cli`, etc.) enable install/upgrade for the matching row.

WinGet IDs in this list were re-verified locally on 2026-11-13. `config/optional-cli.list` is the equivalent list for official scoped npm packages; it currently carries Gemini CLI and DeepSeek Harness because WinGet has no verified packages for them.

### `config/optional-cli.list`

Official npm-distributed AI CLIs. Format: `FLAG|NPM_PACKAGE|DISPLAY_NAME|CLI_TOOL|CLI_CMD`

```
INSTALL_GEMINI_CLI|@google/gemini-cli|Gemini CLI|gemini|gemini --version
INSTALL_DEEPSEEK_HARNESS|@deepseek-ai/dsh|DeepSeek Harness|dsh|dsh --version
```

Cursor Agent (`cursor-agent`) is not installed natively by this Windows script: Cursor's official CLI installer supports macOS, Linux, and Windows through WSL. The Cursor IDE itself and its `cursor` launcher remain covered here.

### DeepSeek Harness and ECC

`--with-deepseek-harness` installs the official `@deepseek-ai/dsh` package and verifies `dsh --version`. DSH discovers `SKILL.md` files natively from project and user `.dsh/skills` / `.agents/skills` roots, so skills do not need conversion.

ECC hook integration is intentionally not automated: it embeds the reviewed ECC checkout's absolute path and modifies a selected DSH profile. Generate the bridge config from that checkout, then mount `@deepseek-ai/dsh-hooks-claude-code` with a bare `insert` in the profile's `cordis.patch.yml`. Always verify with `dsh --profile PROFILE --dump-config`; composition can report a dropped entry on stderr while returning exit code 0.

### `config/cleanup.ini`

Disk cleanup profile:

```ini
CLEANUP_TIER=developer
LANGUAGE=en            # fallback; primary language is config\project.ini

RUN_CLEANMGR=1
CLEANMGR_SAGESET=65535
CLEAR_RECYCLE_BIN=1
CLEAR_LOOSE_FILES=1
```

Before the first `cleanmgr` run, configure categories once manually:

```cmd
cleanmgr /sageset:65535
```

### `config/cleanup.list`

Cleanup targets. Format: `MIN_TIER|SCOPE|PATH|NAME_KEY`

```
safe|user|AppData\Local\Temp|user_temp
safe|user|AppData\Local\NVIDIA\DXCache|nvidia_dxcache
developer|user|AppData\Local\pip\cache|pip_cache
aggressive|user|.nuget\packages|nuget_packages
```

- `SCOPE`: `user` (per profile under `C:\Users`) or `system` (once)
- `NAME_KEY`: localization key (prefix `target.` in `lib/i18n-data.ps1`)

### `config/secrets.env`

Copy `secrets.env.example` → `secrets.env` and add keys:

```ini
OPENROUTER_API_KEY=sk-or-v1-your-key-here
```

> `secrets.env` and `/logs/` are in `.gitignore` — do not commit keys or logs.

## Scheduled run (monthly)

Preview without Administrator rights:

```cmd
register-scheduled-task.cmd --dry-run
```

Run **as Administrator** once to register:

```cmd
register-scheduled-task.cmd
```

Options: `--dry-run`, `--language en|ru|auto`, `--help`.

Task `DevWorkstationMaintenance` runs on the 1st of each month at 09:00.

## Exit codes

| Code | Meaning |
|------|---------|
| `0` | Success. Audit warnings are allowed unless `--strict` is set |
| `1` | Profile differences, missing prerequisite, localization failure, cancelled elevation, failed maintenance or audit, or warnings with `--strict` |
| `2` | Invalid argument, root directory, configuration or incomplete profile operation |

## Project layout

```
dev-workstation-maintenance/
├── LICENSE                        # MIT
├── VERSION                        # Project SemVer (currently 1.7.2)
├── CHANGELOG.md                   # Keep a Changelog
├── SECURITY.md / SECURITY.ru.md   # Security policy (GitHub Security tab)
├── CONTRIBUTING.md / .ru.md       # Contribution guide
├── README.md                      # English (default)
├── README.ru.md                   # Russian
├── .editorconfig                  # Editor encoding and indentation rules
├── .gitattributes                 # Line-ending rules (CRLF for CMD/PS1, LF for YAML)
├── .github/
│   ├── PULL_REQUEST_TEMPLATE.md
│   ├── ISSUE_TEMPLATE/            # bug / feature + config
│   └── workflows/validate.yml     # CI on Windows (PS 5.1 & 7), Linux, and macOS
├── maintain-dev-workstation.cmd   # Main maintenance script
├── audit-workspace.ps1            # Workspace audit entry point
├── developer-profile.ps1          # Private profile CLI
├── install-privacy-hook.ps1       # Optional per-clone Git hook
├── clean_disk.cmd                 # Disk cleanup launcher
├── clean_disk.ps1                 # Cleanup orchestrator (PowerShell)
├── install-openclaw.cmd           # Official OpenClaw installer
├── register-scheduled-task.cmd    # Scheduled task registration
├── config/
│   ├── audit-tools.list           # Command and skill inventory
│   ├── project.ini                # Shared settings (language, version, winget scope)
│   ├── packages.list              # winget packages (base dev stack)
│   ├── optional.ini               # Optional service flags
│   ├── optional-apps.list         # Optional AI IDE / desktop apps
│   ├── optional-cli.list          # Official npm-distributed AI CLIs
│   ├── cleanup.ini                # Disk cleanup profile
│   ├── cleanup.list               # Cleanup targets (tier / scope / path)
│   └── secrets.env.example        # Secrets template
├── lib/
│   ├── audit-tools.ps1            # Command, wrapper and skill discovery
│   ├── audit-probes.ps1           # Version and health checks
│   ├── audit-remotes.ps1          # Read-only remote and branch comparison
│   ├── workspace-audit.ps1        # Git and ECC checks, report aggregation
│   ├── developer-profile.ps1      # Profile storage and comparison
│   ├── profile-inventory.ps1      # Local metadata sources
│   ├── public_guard.py            # Offline Git object checks
│   ├── i18n.ps1                   # Localization core (PowerShell)
│   ├── i18n-data.ps1              # ru / en strings
│   ├── i18n-export.ps1            # Export I18N_* for CMD (+ apply script)
│   ├── i18n.cmd                   # CMD localization loader
│   ├── optional-apps.cmd          # Optional AI desktop / IDE apps (winget)
│   ├── optional-cli.cmd           # Official npm-distributed AI CLIs
│   ├── optional-ai.cmd            # OpenClaw / OpenRouter
│   ├── cleanup-common.ps1         # Shared cleanup helpers
│   ├── cleanup-user.ps1           # Per-user profile cleanup
│   ├── cleanup-system.ps1         # cleanmgr, Recycle Bin, system paths
│   └── cleanup-i18n.ps1           # Compatibility wrapper → i18n.ps1
├── tests/
│   ├── audit.ps1                  # Disposable checkout and audit tests
│   ├── profile.ps1                # Profile migration and storage tests
│   ├── audit-fetch.ps1            # Offline git fetch integration tests
│   ├── audit-remotes.ps1          # Offline remote and branch checks
│   ├── audit-probes.ps1           # Tool and version checks
│   ├── privacy.ps1                # Synthetic privacy fixtures
│   ├── public-index.ps1           # Staged file and report checks
│   ├── test_public_guard.py       # Offline hook and history tests
│   └── validate.ps1               # Syntax, encoding, schema, i18n, cleanup, and CLI checks
└── logs/                          # Logs (gitignored: /logs/)
```

## OpenRouter and Claude Code

When configuring OpenRouter, the script writes to the user environment:

- `OPENROUTER_API_KEY`
- `ANTHROPIC_BASE_URL=https://openrouter.ai/api`
- `ANTHROPIC_AUTH_TOKEN`
- `ANTHROPIC_API_KEY=` (empty string — important for Claude Code)

**Restart the terminal** after install.

## Validation

Stage the intended files and run validation with Windows PowerShell 5.1 or PowerShell 7. These developer checks require Git and Python 3.8+ on PATH.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\validate.ps1
pwsh -NoProfile -File .\tests\validate.ps1
```

Validation checks the Git index for [private data](SECURITY.md#git-privacy-checks) without printing matches. Keep reports and personal tool lists outside Git. The shipped [tool catalog](config/audit-tools.list) is public. Use `-ToolsFile` on `audit-workspace.ps1` to read a private list from another directory.

The validation checks PowerShell syntax, UTF-8 BOM encoding for non-ASCII PowerShell files, CMD CRLF line endings, localization key and placeholder parity, config schemas and shell-safety constraints, duplicate package IDs, cleanup unit behavior (including reparse-point safety), version consistency, full CMD i18n round-trips, and CLI integration/security checks. GitHub Actions runs these checks on Windows (PowerShell 5.1 and 7) and portable checks on Linux and macOS.

### Local push check

Run the [installer](install-privacy-hook.ps1) from a trusted copy of this project. Preview the change, then enable it once per clone.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-privacy-hook.ps1 -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-privacy-hook.ps1
```

The local `pre-push` hook checks outgoing commits and tags, including files deleted before the final commit. It stops a push if it finds private data, an uninspectable file or a configured personal email address in new Git metadata. The installer preserves existing hooks and custom hook paths. See [coverage and limitations](SECURITY.md#git-privacy-checks) before use.

## Security

- Reporting and supported versions: [SECURITY.md](SECURITY.md) / [SECURITY.ru.md](SECURITY.ru.md).
- Prefer `config/secrets.env` (template: `secrets.env.example`) for API keys. The `--openrouter-key` option is convenient but may remain visible in shell history and process inspection.
- `.gitignore` excludes `secrets.env` and `/logs/` by default. Review the index and commit history before sharing.
- The script does not log API key values to `logs/` (including suppressing `reg add` output when writing user env).
- UAC for MSI installers and actual all-profile cleanup is normal Windows behavior.
- Disk cleanup `-DryRun` only shows a plan, does not delete files, and does not request UAC.
- Configured cleanup paths are constrained to their user profile or `%SystemRoot%`; links and reparse points are skipped.

## License

This project is released under the **[MIT](LICENSE)** license (SPDX: `MIT`).

Copyright (c) 2026 [Sergey Bezpalov](https://github.com/sbezpalov) <copyright@bezpalov.com>

You may freely use, copy, modify, distribute, and sell copies provided the copyright notice and license text are retained. Software is provided “as is”, without warranty.

Full text: [LICENSE](LICENSE) in the repository root.

## Author

[Sergey Bezpalov](https://github.com/sbezpalov)
