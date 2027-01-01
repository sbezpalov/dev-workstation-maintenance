[CmdletBinding()]
param(
    [string]$Root,
    [string]$ToolsFile,
    [ValidateSet('en','ru','auto')][string]$Language,
    [switch]$Docs,
    [switch]$Json,
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
if (-not $PSBoundParameters.ContainsKey('Root')) { $Root = Split-Path -Parent $PSScriptRoot }
if (-not $PSBoundParameters.ContainsKey('ToolsFile')) { $ToolsFile = Join-Path $PSScriptRoot 'config/audit-tools.list' }
. (Join-Path $PSScriptRoot 'lib/workspace-audit.ps1')

function Write-AuditReport {
    param($Report)
    if ($Report.problem) { Write-Output (L "audit.$($Report.problem)") }
    if ($Report.exitCode -eq 2) { return }
    $summary = $Report.summary
    Write-Output (L 'audit.tools' $summary.available $summary.tools)
    foreach ($tool in $Report.tools) {
        if ($tool.status -eq 'ok') { continue }
        $level = if ($tool.required) { 'error' } else { 'warning' }
        Write-Output ("  [{0}] {1} {2} - {3}" -f (L "audit.$level"), (L "audit.$($tool.type)"), $tool.name, (L "audit.$($tool.status)"))
    }

    Write-Output (L 'audit.repositories' $summary.repositories $Report.root)
    foreach ($repo in $Report.repositories) {
        $git = $repo.git
        $parts = @(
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
    }
    if ($Report.skippedDirectories.Count) { Write-Output (L 'audit.skipped' ($Report.skippedDirectories -join ', ')) }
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
    $report = Invoke-WorkspaceAudit -Root $Root -ToolsFile $ToolsFile -Docs:$Docs -Strict:$Strict -OnRepository $progress
} finally {
    if ($progress) { Write-Progress -Activity (L 'audit.progress') -Completed }
}
if ($Json) { $report | ConvertTo-Json -Depth 8 }
else { Write-AuditReport $report }
exit $report.exitCode
