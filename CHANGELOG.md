# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Optional local Git `pre-push` protection for this text-only project. Check every outgoing commit and annotated tag before transfer, including intermediate snapshots and configured personal email addresses in metadata.
- Validate raw Git objects against staged or committed ignore rules, private filenames, encoded reports and common exports. Exercise the hook against a disposable local receiver and check reachable history in CI.
- Private developer inventories with `--profile save`, `show`, `check` and `update`. Compare local tools, apps, Git commits, skills, packages, editor extensions, MCP names and plugins before moving or servicing a workstation.
- Optional local sources, offline restore hints, a previous snapshot on update and Git safeguards for private profile files.

- Local `--audit` for one checkout or a directory of repositories, with Git tracking and conflict status, configurable command and skill checks, and optional ECC documentation checks via `--docs`
- Optional `--fetch` to refresh only the current branch's remote-tracking ref with non-interactive authentication, explicit failure categories and no changes to local branches, working files or the index
- Optional `--check-remotes` to verify every remote, compare advertised branches with tracking refs and check all local branches, including branches without an upstream. Reports flag duplicate URLs, separate push destinations, stale refs and default branch drift without exposing connection details.
- Offline tests for secondary remote failures, partial fetch mappings, local history already published on another branch and redaction in JSON and localized reports
- Ignore local audit reports and common credential files. Validation checks the Git index for private data patterns and renamed workspace reports without printing matches.
- Optional `--check-tools` for CLI and skill health, installed versions, minimum versions and file fingerprints. Both new options support `--dry-run` and structured JSON results
- Offline Git bundle tests for preserving staged, unstaged and untracked changes, plus tests for probe output, unknown commands, skill metadata, version comparisons and engine checksums
- English and Russian summaries, versioned JSON output, `--strict` handling of warnings and isolated workspace tests in both PowerShell hosts
- `.editorconfig` and expanded `.gitattributes` for consistent line endings and encodings across platforms
- `--dry-run`, `--language`, and `--help` / `-h` / `/?` support for `register-scheduled-task.cmd`
- Comprehensive validation coverage in `tests/validate.ps1`: UTF-8 BOM check for non-ASCII PowerShell scripts, localization placeholder parity, config shell-safety validation, cleanup unit tests, full CMD i18n round-trip checks, and CLI security/integration tests
- Documented script exit codes (`0`, `1`, `2`) in `README.md` and `README.ru.md`

### Changed

- Use a dedicated copyright mailbox in the MIT notice and both READMEs. The Git privacy check rejects personal addresses in new notices even when all three copies agree. Keep vulnerability reports separate through GitHub Security Advisories or the security mailbox.
- Mark human-readable profile and audit output as private. Preserve JSON output. Resolve the default profile root in direct Windows PowerShell 5.1 launches.
- Bumped the development version to `1.7.2`
- PATH refresh in `maintain-dev-workstation.cmd` now deduplicates entries and expands environment variables safely without `call set` re-parsing or 8191-character overflow
- `winget` up-to-date and already-installed exit codes (`-1978335189`, `-1978335135`) are recognized as clean successes without spurious scope-fallback retries
- Python/pip maintenance checks pip module availability, invokes the resolved Python executable directly, and parses outdated packages via `--format=freeze` with safe package-name filtering
- Optional desktop app health checks run `winget list` once per app with `--accept-source-agreements`
- Maintenance returns exit code `1` when package or optional service operations fail while still running health checks and summary output
- `clean_disk.ps1` UAC elevation preserves the active PowerShell host (`pwsh` vs `powershell.exe`), quotes script paths with spaces, and propagates the elevated exit code
- GitHub Actions workflow now configures `concurrency` cancellation for superseded runs

### Fixed

- Return a successful validation status to GitHub Actions after all assertions pass, even when the last test expects a nonzero command exit code.
- CMD localization validation now preserves exclamation marks in the temporary output path
- `--openclaw-npm` CLI flag is no longer overwritten by `OPENCLAW_INSTALL_METHOD` in `config/optional.ini`
- CMD i18n export no longer doubles `"` quotes or breaks on messages containing quotes and pipes (`openclaw.dry_full`, `register.created`, `register.run_manual`)
- `!TASK_NAME!` in `register-scheduled-task.cmd` and `!RC!` in `install-openclaw.cmd` now expand properly instead of printing literal placeholders
- `lib/optional-ai.cmd` now uses `call openclaw onboard --install-daemon`, checks all `reg add` results before reporting success, and preserves `!` / `^` characters in API keys loaded from CLI or `config/secrets.env`
- `lib/optional-apps.cmd` now prints its summary when optional installs fail even if `APPS_OK=0`
- `maintain-dev-workstation.cmd` initializes all optional `INSTALL_*` flags cleanly (preventing ambient environment leakage), defers creating `logs/` until after `--help` and argument validation, and avoids same-second log filename collisions
- `clean_disk.ps1` strictly validates `cleanup.ini` tiers, booleans, inline `#` comments, and `CLEANMGR_SAGESET` bounds (`0..65535`), and formats the `cleanmgr /sageset` hint with the configured value
- Non-elevated `clean_disk.ps1 -DryRun` runs no longer emit terminating `Get-CimInstance` errors when WMI/CIM access is restricted
- `Test-PathHasReparsePoint` no longer strips the trailing backslash from drive roots (`C:\` -> `C:`), and `Get-UserProfilePaths` checks root boundaries with `Test-PathWithinRoot`
- Cross-platform path joining in `tests/validate.ps1`, `lib/i18n-export.ps1`, `lib/cleanup-common.ps1`, and `clean_disk.ps1` now uses portable separators

### Security

- Validated `--language` and CLI arguments before invoking `lib/i18n.cmd` across all CMD entrypoints, and enforced an allowlist + generated-file path verification inside `lib/i18n.cmd` to prevent command injection
- Replaced shallow `Remove-Item -Recurse` in `Clear-FolderSafely` with safe iterative bottom-up deletion that checks `ReparsePoint` at every directory depth and removes files with `-LiteralPath`
- Hardened loose-file deletion in `lib/cleanup-user.ps1` with `ReparsePoint` checks, `-LiteralPath`, and freed-byte accounting
- Replaced arbitrary argument passthrough in `clean_disk.cmd` with explicit option parsing and validation
- Validated and quoted `OPENROUTER_CLI_PACKAGE` before `npm install` and enforced TLS 1.2+ / `$ErrorActionPreference = 'Stop'` for the optional OpenClaw installer
- Updated `SECURITY.md` and `SECURITY.ru.md` supported versions (`1.2.x`) and threat guidance

## [1.2.0] - 2026-11-13

### Added

- Optional DeepSeek Harness installation and health checks via the official `@deepseek-ai/dsh` package and `--with-deepseek-harness`
- DeepSeek Harness guidance for native skill roots and the separate ECC hooks bridge workflow

## [1.1.0] - 2026-11-13

### Added

- Full optional AI workstation coverage for Codex, Kimi, Gemini CLI, Devin, GitHub Copilot CLI, Windsurf, OpenCode, Aide, and all Antigravity surfaces
- Config-driven official npm CLI installation via `config/optional-cli.list`
- Portable validation jobs on macOS and Linux
- Windows CI and `tests/validate.ps1` for syntax, localization, config schema, path, and CMD smoke checks
- Explicit `--pause` option for the disk-cleanup launcher

### Changed

- Optional app discovery is data-driven, so `--with-ai-apps` automatically includes new WinGet and npm entries
- ChatGPT/Codex desktop now uses the verified `OpenAI.ChatGPT` WinGet package instead of the legacy Store product ID
- WinGet IDs for the complete optional app set were re-verified with WinGet on 2026-11-13
- WinGet operations now use exact package ID matching; all configured IDs were verified with WinGet 1.29.290 on 2026-08-26
- Maintenance accepts `auto` as an explicit CLI language and rejects unknown or incomplete arguments
- Disk-cleanup dry-runs no longer request UAC
- PATH refresh merges registry entries with the current session so version-manager and shim paths are preserved

### Fixed

- Localization initialization now falls back to the project log directory when `%TEMP%` is unavailable
- Health checks verify that WinGet is executable, avoid early exit after the first CLI app, and use the valid PowerShell version flag
- CMD help no longer leaks caret escaping around `|`
- Disk-cleanup launcher now expands localized variables, forwards exit codes, and accepts language options in any position
- `--skip-winget` no longer requires WinGet unless an optional WinGet app was requested
- Desktop-only optional app rows now follow the documented five-field schema
- Zero-valued localized summary fields are formatted correctly
- Concurrent CMD launches no longer collide on the temporary localization file

### Security

- Cleanup paths are constrained to their profile or `%SystemRoot%`, and reparse points are skipped
- WinGet package selection uses `--exact` to prevent ambiguous matches

## [1.0.0] - 2026-07-28

### Added

- SemVer baseline via root `VERSION` and `config/project.ini`
- English as the default language for docs and UI (`README.md`, `LANGUAGE=en`); Russian alternative: `README.ru.md` / `--language ru`
- Optional ChatGPT desktop (Microsoft Store) and Codex CLI (`--with-chatgpt`, `--with-codex-cli`)
- Community health: `SECURITY.md`, `CONTRIBUTING.md`, GitHub issue/PR templates
- `CHANGELOG.md`

### Fixed

- OpenRouter user-env registration no longer redirects `reg add` output (which could include secret values) into maintain logs

### Notes

- Desktop ChatGPT from the Store is a single OpenAI app (`OpenAI.Codex_*`) that already includes the Codex agent; only Codex CLI is a separate package

[1.0.0]: https://github.com/sbezpalov/dev-workstation-maintenance/releases/tag/v1.0.0
[1.1.0]: https://github.com/sbezpalov/dev-workstation-maintenance/compare/v1.0.0...v1.1.0
[1.2.0]: https://github.com/sbezpalov/dev-workstation-maintenance/compare/v1.1.0...v1.2.0
[Unreleased]: https://github.com/sbezpalov/dev-workstation-maintenance/compare/v1.2.0...HEAD
