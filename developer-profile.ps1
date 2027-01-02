[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('save','show','check','update')][string]$Action,
    [string]$Root,
    [string]$ProfileDirectory,
    [ValidateSet('en','ru','auto')][string]$Language,
    [switch]$DryRun,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
if (-not $PSBoundParameters.ContainsKey('Root')) { $Root = Split-Path -Parent $PSScriptRoot }
. (Join-Path $PSScriptRoot 'lib/developer-profile.ps1')

function Format-ProfileItem {
    param($Item)
    $info = @($Item.version,$Item.branch,$Item.source) | Where-Object { $_ }
    return "$($Item.scope) / $($Item.name)  " + ($info -join ' | ')
}

function Write-ProfileResult {
    param($Report)
    if ($Report.problem) { Write-Output (L "profile.$($Report.problem)"); return }
    Write-Output '[private-inventory]'
    Write-Output (L "profile.$($Report.status)")
    $counts = foreach ($kind in $Report.counts.Keys) {
        "$(L "profile.$kind") $($Report.counts[$kind])"
    }
    Write-Output ($counts -join ', ')
    if ($Report.profile) {
        foreach ($group in $Report.profile.entries | Group-Object type) {
            Write-Output ("`n" + (L "profile.$($group.Name)"))
            foreach ($item in $group.Group) { Write-Output ('  ' + (Format-ProfileItem $item)) }
        }
    }
    foreach ($diff in $Report.differences) {
        $item = if ($diff.expected) { $diff.expected } else { $diff.current }
        $line = "[$(L "profile.$($diff.change)")] $(L "profile.$($item.type)")  " + (Format-ProfileItem $item)
        if ($diff.change -eq 'changed') { $line += '  ->  ' + (Format-ProfileItem $diff.current) }
        Write-Output $line
    }
}

$report = Invoke-DeveloperProfile -Action $Action -Root $Root -ProfileDirectory $ProfileDirectory -DryRun:$DryRun
if ($Json) {
    $report | ConvertTo-Json -Depth 7
} else {
    . (Join-Path $PSScriptRoot 'lib/i18n.ps1')
    if (-not $Language) { $Language = Get-ProjectLanguagePreference -ProjectIni (Join-Path $PSScriptRoot 'config/project.ini') }
    Initialize-ProjectLanguage -Override $Language
    Write-ProfileResult $report
}
exit $report.exitCode
