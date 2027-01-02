[CmdletBinding()]
param(
    [string]$Root,
    [string]$ToolsFile,
    [ValidateSet('en','ru','auto')][string]$Language,
    [switch]$Docs,
    [switch]$Fetch,
    [switch]$CheckRemotes,
    [switch]$CheckTools,
    [switch]$DryRun,
    [switch]$Json,
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
if (-not $PSBoundParameters.ContainsKey('Root')) { $Root = Split-Path -Parent $PSScriptRoot }
if (-not $PSBoundParameters.ContainsKey('ToolsFile')) { $ToolsFile = Join-Path $PSScriptRoot 'config/audit-tools.list' }
. (Join-Path $PSScriptRoot 'lib/workspace-audit.ps1')

function Write-RemoteCheck {
    param($Check)
    if (-not $Check.remotes.Count) { Write-Output ('    ' + (L "audit.remote.$($Check.status)")) }
    foreach ($remote in $Check.remotes) {
        $parts = @(
            if ($remote.status -in @('ok','warning')) {
                L 'audit.remote.refs' $remote.matched $remote.serverBranches
            } else { L "audit.remote.$($remote.status)" }
            if ($remote.reason) { L "audit.reason.$($remote.reason)" }
            if ($remote.duplicateOf) { L 'audit.remote.duplicate' $remote.duplicateOf }
            if ($remote.fetchUrls -gt 1) { L 'audit.remote.multiple' $remote.fetchUrls }
            if ($remote.pushDiffers) { L 'audit.remote.push' }
            if ($remote.headMismatch) { L 'audit.remote.head' $remote.defaultBranch }
            if ($remote.excluded) { L 'audit.remote.excluded' $remote.excluded }
            foreach ($kind in 'changed','missing','stale') {
                $refs = $remote.$kind
                if ($refs.Count) {
                    $names = ($refs | Select-Object -First 5) -join ', '
                    if ($refs.Count -gt 5) { $names += ', ...' }
                    L "audit.remote.$kind" $refs.Count $names
                }
            }
        )
        Write-Output ("    {0}  {1}" -f $remote.name, ($parts -join ' | '))
    }
    foreach ($branch in $Check.branches) {
        if ($branch.status -in @('synced','planned')) { continue }
        $details = if ($null -ne $branch.ahead) { "+$($branch.ahead) -$($branch.behind)" }
            else { L "audit.branch.$($branch.status)" }
        Write-Output ("    {0}  {1}" -f $branch.name, $details)
    }
}

function Write-AuditReport {
    param($Report)
    if ($Report.problem) { Write-Output (L "audit.$($Report.problem)") }
    if ($Report.exitCode -eq 2) { return }
    Write-Output '[private-inventory]'
    $summary = $Report.summary
    Write-Output (L 'audit.tools' $summary.available $summary.tools)
    foreach ($tool in $Report.tools) {
        if ($tool.status -eq 'ok' -and -not $Report.toolChecksRequested) { continue }
        $level = 'ok'
        $details = if ($tool.status -ne 'ok') { L "audit.$($tool.status)" } else {
            L "audit.probe.$($tool.check.status)"
        }
        if ($tool.status -ne 'ok' -or $tool.check.status -notin @('passed','planned')) {
            $level = if ($tool.required) { 'error' } else { 'warning' }
        }
        if ($tool.check.version) { $details = "$($tool.check.version) - $details" }
        if ($tool.check.expectedEngine) { $details += " (engine $($tool.check.expectedEngine))" }
        if ($tool.check.revision) { $details += " $($tool.check.revision)" }
        if ($tool.minimum) { $details += " (>= $($tool.minimum))" }
        Write-Output ("  [{0}] {1} {2} - {3}" -f (L "audit.$level"), (L "audit.$($tool.type)"), $tool.name, $details)
    }
    if ($Report.toolChecksRequested) {
        Write-Output (L 'audit.probes' $summary.probesPassed $summary.probesFailed $summary.probesSkipped $summary.versions)
    }

    Write-Output (L 'audit.repositories' $summary.repositories $Report.root)
    foreach ($repo in $Report.repositories) {
        $git = $repo.git
        $parts = @(
            if ($Report.fetchRequested) { L "audit.fetch.$($git.fetch)" }
            if ($git.fetchReason) { L "audit.reason.$($git.fetchReason)" }
            if ($git.status -eq 'ok') {
                $git.branch
                if ($null -ne $git.behind) { "+$($git.ahead) -$($git.behind)" }
                elseif ($git.upstream) { L 'audit.unknownTracking' }
                else { L 'audit.noTracking' }
                if ($git.dirty) { L 'audit.dirty' }
                if ($git.conflicts) { L 'audit.conflicts' $git.conflicts }
            } else { L "audit.git.$($git.status)" }
            if ($repo.readme -eq $false) { L 'audit.noReadme' }
            if ($Report.docsRequested) { "ECC " + (L "audit.docs.$($repo.docs.status)") }
            foreach ($finding in $repo.docs.findings) {
                L 'audit.findings' $finding.section $finding.warnings $finding.errors
            }
        )
        Write-Output ("  [{0}] {1}  {2}" -f (L "audit.$($repo.status)"), $repo.name, ($parts -join ' | '))
        if ($Report.remoteChecksRequested) { Write-RemoteCheck $git.remoteCheck }
    }
    if ($Report.skippedDirectories.Count) { Write-Output (L 'audit.skipped' ($Report.skippedDirectories -join ', ')) }
    if ($Report.fetchRequested) {
        Write-Output (L 'audit.fetch' $summary.fetched $summary.fetchFailed $summary.fetchSkipped)
    }
    if ($Report.remoteChecksRequested) {
        $counts = $summary.remoteChecks
        Write-Output (L 'audit.remotes' $counts.checked $counts.total $counts.failed $counts.planned)
        if (-not $Report.dryRun) {
            Write-Output (L 'audit.remote.summary' $counts.matched $counts.serverBranches $counts.changed $counts.missing $counts.stale $counts.excluded)
            Write-Output (L 'audit.branch.summary' $counts.localBranches $counts.ahead $counts.behind $counts.unknown $counts.untracked $counts.contained)
        }
    }
    if ($Report.docsRequested) {
        Write-Output (L 'audit.docs' $summary.docsChecked $summary.repositories $summary.docsWarnings $summary.docsErrors)
    }
    Write-Output (L 'audit.summary' $summary.dirty $summary.ahead $summary.behind $summary.conflicts $summary.warnings $summary.errors $Report.exitCode)
}

$progress = $null
if (-not $Json) {
    . (Join-Path $PSScriptRoot 'lib/i18n.ps1')
    if (-not $Language) { $Language = Get-ProjectLanguagePreference -ProjectIni (Join-Path $PSScriptRoot 'config/project.ini') }
    Initialize-ProjectLanguage -Override $Language
    if (-not [Console]::IsOutputRedirected) {
        $progress = { param($Name) Write-Progress -Activity (L 'audit.progress') -Status $Name }
    }
}
try {
    $report = Invoke-WorkspaceAudit -Root $Root -ToolsFile $ToolsFile -Docs:$Docs -Strict:$Strict `
        -Fetch:$Fetch -CheckRemotes:$CheckRemotes -CheckTools:$CheckTools -DryRun:$DryRun -OnRepository $progress
} finally {
    if ($progress) { Write-Progress -Activity (L 'audit.progress') -Completed }
}
if ($Json) { $report | ConvertTo-Json -Depth 8 }
else { Write-AuditReport $report }
exit $report.exitCode
