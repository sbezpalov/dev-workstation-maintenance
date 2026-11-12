# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
