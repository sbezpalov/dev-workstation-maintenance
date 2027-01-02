[CmdletBinding()]
param(
    [string]$Repository,
    [ValidateSet('en','ru','auto')][string]$Language,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
if (-not $PSBoundParameters.ContainsKey('Repository')) { $Repository = $PSScriptRoot }
. (Join-Path $PSScriptRoot 'lib/i18n.ps1')
. (Join-Path $PSScriptRoot 'lib/audit-tools.ps1')
if (-not $Language) { $Language = Get-ProjectLanguagePreference -ProjectIni (Join-Path $PSScriptRoot 'config/project.ini') }
Initialize-ProjectLanguage -Override $Language

function Assert-LocalHookPath {
    param([string]$Path, [switch]$Directory)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                    ($item.PSIsContainer -ne [bool]$Directory))) { throw 'conflict' }
}

function Install-HookFile {
    param([string]$Path, [byte[]]$Bytes, [switch]$Executable, [switch]$Preview)
    Assert-LocalHookPath $Path
    if ([IO.File]::Exists($Path)) {
        if (([IO.FileInfo]$Path).Length -ne $Bytes.Length -or
            -not [Linq.Enumerable]::SequenceEqual([IO.File]::ReadAllBytes($Path), $Bytes)) { throw 'conflict' }
        if ($Executable -and $env:OS -ne 'Windows_NT') {
            & test -x $Path
            if ($LASTEXITCODE) { throw 'conflict' }
        }
        return
    }
    if ($Preview) { return }
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $stream = [IO.File]::Open($temporary, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        try { $stream.Write($Bytes, 0, $Bytes.Length) } finally { $stream.Dispose() }
        if ($Executable -and $env:OS -ne 'Windows_NT') {
            & chmod 755 $temporary
            if ($LASTEXITCODE) { throw 'conflict' }
        }
        # The two-argument overload never replaces an existing hook.
        [IO.File]::Move($temporary, $Path)
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
    }
}

try {
    $root = (Get-Item -LiteralPath $Repository -Force).FullName
    $git = Find-AuditApplication git
    $python = Find-AuditApplication python3
    if (-not $python) { $python = Find-AuditApplication python }
    if (-not $git -or -not $python) { throw 'requirements' }
    & $python -I -B -S -c 'import sys; sys.exit(sys.version_info < (3, 8))' 2>$null
    if ($LASTEXITCODE) { throw 'requirements' }

    $dotGit = Join-Path $root '.git'
    $hooks = Join-Path $dotGit 'hooks'
    foreach ($directory in $root,$dotGit,$hooks) { Assert-LocalHookPath $directory -Directory }
    $gitDirs = @(& $git -C $root rev-parse --git-dir --git-common-dir 2>$null)
    if ($LASTEXITCODE -or ($gitDirs -join '|') -cne '.git|.git' -or -not [IO.Directory]::Exists($dotGit)) { throw 'conflict' }
    & $git -C $root config --get core.hooksPath 2>$null | Out-Null
    if ($LASTEXITCODE -ne 1) { throw 'conflict' }
    & $git -C $root config --get-regexp '^hook\..*\.event$' '^pre-push$' 2>$null | Out-Null
    if ($LASTEXITCODE -ne 1) { throw 'conflict' }

    $source = Join-Path $PSScriptRoot 'lib/public_guard.py'
    Assert-LocalHookPath $source
    $digest = & $git -C $root hash-object --no-filters -- $source 2>$null
    if ($LASTEXITCODE -or $digest -cnotmatch '^(?:[0-9a-f]{40}|[0-9a-f]{64})$') { throw 'requirements' }
    $bytes = [IO.File]::ReadAllBytes($source)
    $shell = @'
#!/bin/sh
# Dev Workstation Maintenance. Local copy, independent of the checked out branch.
guard="$(dirname "$0")/dwm-public-guard.py"
status=2
if [ "$(git hash-object --no-filters -- "$guard" 2>/dev/null)" = '@DIGEST@' ]; then
    '@PYTHON@' -I -S -B "$guard" --pre-push "$1" 2>/dev/null
    status=$?
fi
case "$status" in
    0) exit 0 ;;
    1) echo '[privacy] @BLOCKED@' >&2 ;;
    3) echo '[privacy] @EMAIL@' >&2 ;;
    *) echo '[privacy] @INCOMPLETE@' >&2 ;;
esac
exit 1
'@
    $values = @{
        '@DIGEST@'=$digest; '@PYTHON@'=$python.Replace('\','/')
        '@BLOCKED@'=(L 'privacy.blocked'); '@EMAIL@'=(L 'privacy.email'); '@INCOMPLETE@'=(L 'privacy.incomplete')
    }
    foreach ($key in $values.Keys) {
        if ($values[$key] -match "['\r\n]") { throw 'requirements' }
        $shell = $shell.Replace($key, $values[$key])
    }
    $wrapper = [Text.Encoding]::UTF8.GetBytes($shell.Replace([string][char]13, '') + [char]10)
    $hook = Join-Path $hooks 'pre-push'
    $guard = Join-Path $hooks 'dwm-public-guard.py'
    # Check both destinations before writing either one.
    Install-HookFile $hook $wrapper -Executable -Preview
    Install-HookFile $guard $bytes -Preview
    if ($DryRun) {
        Write-Output (L 'privacy.preview')
    } else {
        [void][IO.Directory]::CreateDirectory($hooks)
        Install-HookFile $guard $bytes
        Install-HookFile $hook $wrapper -Executable
        Write-Output (L 'privacy.installed')
    }
    exit 0
} catch {
    if ($_.Exception.Message -eq 'requirements') { Write-Output (L 'privacy.requirements') }
    else { Write-Output (L 'privacy.conflict') }
    exit 2
}
