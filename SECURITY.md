# Security Policy

**English** · [Русский](SECURITY.ru.md)

## Supported versions

| Version | Supported |
|---------|-----------|
| 1.7.x   | Yes       |
| 1.6.x   | Yes       |
| 1.5.x   | Yes       |
| 1.4.x   | Yes       |
| 1.3.x   | Yes       |
| 1.2.x   | Yes       |
| < 1.2   | No        |

## Reporting a vulnerability

Please **do not** open a public GitHub issue for security problems.

Report privately via one of:

1. [GitHub Security Advisories](https://github.com/sbezpalov/dev-workstation-maintenance/security/advisories/new) (preferred)
2. Email <security@bezpalov.com>

Include:

- Affected version (`VERSION` file / `config/project.ini`)
- Description and impact
- Steps to reproduce (or a minimal PoC)
- Whether the issue is already public elsewhere

You should receive an acknowledgement within **7 days**. We aim to publish a fix or mitigation guidance as soon as practical.

## What this project handles

This repository is a **local Windows maintenance toolkit** (`cmd` / PowerShell / `winget`). It may:

- Install or upgrade software with administrator rights
- Read API keys from `config/secrets.env` or CLI flags
- Write environment variables under `HKCU\Environment`
- Delete caches and temp files on the system drive during cleanup

### Workspace audit

Run `--audit` without elevation on local checkouts you trust. Git reads repository configuration and worktree metadata. Use a trusted PATH for Git and Python. The optional `--docs` flag executes the installed ECC skill in your user profile, which can point to a separate checkout. Review its source and workspace profile before use.

- `--fetch` allows HTTPS, SSH and local Git transports for the tracked upstream. It writes Git objects and remote-tracking refs. Check your remotes and configured credential helpers first. SSH requires an already trusted host and a non-interactive OpenSSH configuration.
- `--check-remotes` contacts the first effective fetch URL of **every** configured remote, including unused ones. Review Git URL rewrites, SSH aliases and authentication settings first. The read-only probe uses the same transport restrictions as fetch, disables HTTP redirects and never sends a push. A successful response proves read access only.
- `--check-tools` runs fixed probes for known tools on PATH and may invoke the installed ECC script with `--help`. Only enable it with trusted executables, wrappers and user profiles. Use `--dry-run` to preview network operations and tool probes.

The report omits remote URLs, changed file names and raw process output. It includes local paths, repository names, remote and branch names and, when requested, installed versions and fingerprints. Treat saved reports as private and review them before sharing.

### Git privacy checks

Only the designated copyright mailbox in [LICENSE](LICENSE) is allowed in the copyright notices. Each root file `LICENSE`, `README.md` and `README.ru.md` must contain one notice with the same year, holder and address. The guard checks this address independently of `user.email`. It rejects copies, extra occurrences and use in Git metadata. All other privacy checks still apply.

The former notice in the published commit `f680859` is accepted only during historical scans and when that commit already belongs to the destination's known history. Copying that notice into a new commit fails the check. Older snapshots can predate the contact.

The shipped tool catalog and built-in probes reveal which tools the project supports. Anyone can read additions to `config/audit-tools.list`. Keep personal lists outside the checkout. The guard blocks standalone copies in the same list format under other paths, even after renaming. Git ignores `audit-tools.local*` by default. Local index and push checks also flag configured personal addresses in filenames and contents.

Review `git diff --cached` and run [validation](tests/validate.ps1). The [guard](lib/public_guard.py) reads staged or committed Git objects directly, including files marked binary. It checks paths, the snapshot's `.gitignore` rules, private key headers, common tokens, URL credentials, home directory paths, private IPv4 addresses and signatures of audit reports, profiles, source settings, restore guides and common JSON, CSV and text exports. Keep the `[private-inventory]` marker on saved console output.

The [optional local hook](README.md#local-push-check) inspects every proposed ref update before Git transfers objects. It scans each commit since the remote tip, including merges, messages and intermediate files. For new refs it scans all reachable content. It checks annotated tags and blocks configured `user.email` values in new commit and tag metadata, except GitHub noreply addresses. When creating a ref, it uses existing tracking refs for that remote to avoid flagging old email addresses. Review identities separately, especially when using different settings or pushing to a new destination.

This project ships text. The guard stops on archives, unreadable content, files over 8 MiB, links, submodules, missing objects and shallow history during a push. It cannot recognize every secret, encoded fragment, handwritten list or individual tool name. On failure check the outgoing range locally, including commit metadata. Removing a file from the tip leaves earlier commits intact. Rotate any credentials already disclosed.

The installer stores `pre-push` and a pinned `dwm-public-guard.py` in `.git/hooks`. Switching branches does not update the copy. To update, review the new guard, move both managed files to a private backup and run the installer again. A different hook, a custom `core.hooksPath` or a linked worktree requires manual integration in the main clone. The installer leaves conflicts untouched.

Other clones, clients that skip hooks and `git push --no-verify` can bypass local checks. GitHub Actions scans history reachable from the checked-out commit **after** upload. For an offline content check run `python -I -S -B lib/public_guard.py --history`. This mode checks the copyright mailbox without reading local email settings. Exit codes are 0 for a clean scan, 1 for private or opaque data, 2 for an incomplete scan and 3 for an email or copyright notice violation.

### Private developer profile

`--profile` is opt-in. The profile, source settings, previous snapshot and any exported lists belong in a private local folder outside source control. The default folder inherits the user's filesystem permissions. Its JSON files are plain text. Keep backups private and avoid shared or synced folders.

- A scan reads trusted local configuration and tool manifests. It retains names, versions, fingerprints, relative source hints, simple GitHub project identifiers, branches and commit IDs. It omits arbitrary remote URLs, configuration bodies, MCP arguments, credentials and environment values.
- Review the names and hints before sharing any output. Even a repository name can be confidential. Profile checks use the same fixed probes as `--check-tools`. Only use trusted workspaces, skill links and tool installations.
- Back up repositories without remotes, uncommitted changes, local wrappers and settings separately. On a replacement machine, configure sign-in and secrets through their original providers.
- `.gitignore` covers typical profile filenames. Validation also looks for renamed JSON profiles and source settings in the index. Neither safeguard replaces reviewing the staged diff.

### Secrets

- Store keys only in `config/secrets.env` (gitignored) or pass them via CLI for a single run
- Prefer `secrets.env.example` as the template — never commit real values
- Logs under `logs/` must not contain secret values; if you find a leak, report it as a vulnerability
- Rotate any key that may have appeared in a shell history, screenshot, or shared log

### Elevated execution

- Prefer reviewing `--dry-run` / `-DryRun` output before applying changes
- Run machine-scoped `winget` and full-profile disk cleanup only when you intend to elevate (UAC)
- Scheduled task registration (`register-scheduled-task.cmd`) should be done consciously as Administrator (use `--dry-run` first to preview)

### Remote scripts and cleanup safety

- Optional OpenClaw installation (`install-openclaw.cmd` or `--with-openclaw`) fetches `https://openclaw.ai/install.ps1` over HTTPS (TLS 1.2+ enforced). Prefer `--openclaw-npm` if you want to avoid executing a remote script directly
- Disk cleanup constrains every target to its user profile or `%SystemRoot%`, skips reparse points (symlinks and junctions) at every directory level, and removes loose files using literal paths

## Out of scope

- Vulnerabilities in third-party packages installed by `winget` / npm / pip (report upstream)
- Local misconfiguration (weak Windows account, shared admin session, world-readable `secrets.env`)
