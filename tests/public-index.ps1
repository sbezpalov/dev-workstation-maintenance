# Run the trusted project guard against the target index, including fixtures.
# Suppress native errors which can contain paths or private data.
. (Join-Path $PSScriptRoot '../lib/audit-tools.ps1')

function Get-PrivacyPython {
    $python = Find-AuditApplication python3
    if (-not $python) { $python = Find-AuditApplication python }
    return $python
}

function Test-PublicIndex {
    param([string]$Root)
    $python = Get-PrivacyPython
    if (-not $python) { return $false }
    $guard = Join-Path $PSScriptRoot '../lib/public_guard.py'
    Push-Location -LiteralPath $Root -ErrorAction Stop
    try {
        & $python -I -B -S $guard --index 2>$null
        return ($LASTEXITCODE -eq 0)
    } catch { return $false }
    finally { Pop-Location }
}
