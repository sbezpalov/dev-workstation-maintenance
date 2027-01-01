# Sourced by audit.ps1. Use isolated tool manifests and fixed, offline probes.
$probeList = Join-Path $sandbox 'probes.list'
$probeFile = Join-Path $skill 'SKILL.md'
$probeParams = @{ Root=$linked; ToolsFile=$probeList; UserHome=$profileDir }
[IO.File]::WriteAllText($probeList, "required|skill|fixture|1.2.0`noptional|command|dwm-missing`nrequired|command|pwsh", $utf8)
$manifest = "---`nname: fixture`ndescription: >-`n  Local fixture`nversion: 1.10.0`n---`n# Local"
[IO.File]::WriteAllText($probeFile, $manifest, $utf8)
$basic = Invoke-WorkspaceAudit @probeParams
Assert-Audit ($basic.toolChecksRequested -eq $false -and $basic.summary.probesPassed -eq 0) 'no active probes by default'
$plan = Invoke-WorkspaceAudit @probeParams -CheckTools -DryRun
Assert-Audit ($plan.tools[0].check.status -eq 'planned' -and $plan.summary.probesPassed -eq 0) 'preview must not run tools'
$active = Invoke-WorkspaceAudit @probeParams -CheckTools
Assert-Audit ($active.toolChecksRequested -and $active.summary.probesPassed -ge 3 -and $active.exitCode -eq 0) 'healthy tool checks'
$gitCheck = ($active.tools | Where-Object name -eq 'git').check
Assert-Audit ($gitCheck.status -eq 'passed' -and $gitCheck.version -match '^\d+\.\d+') 'real Git version'
$psCheck = ($active.tools | Where-Object name -eq 'pwsh').check
Assert-Audit ($psCheck.status -eq 'passed' -and $psCheck.version -match '^\d+\.\d+') 'PowerShell health'
$skillCheck = ($active.tools | Where-Object name -eq 'fixture').check
Assert-Audit ($skillCheck.status -eq 'passed' -and $skillCheck.version -eq '1.10.0') 'semantic version comparison is numeric'
Assert-Audit (($active.tools | Where-Object name -eq 'dwm-missing').check.status -eq 'skipped') 'missing command is not executed'
Assert-Audit (($active | ConvertTo-Json -Depth 9) -notmatch 'PRIVATE_STDERR|Local fixture') 'no raw errors or skill contents'

[IO.File]::WriteAllText($probeFile, $manifest.Replace('1.10.0','1.1.9'), $utf8)
$old = Invoke-WorkspaceAudit @probeParams -CheckTools
Assert-Audit ($old.exitCode -eq 1 -and ($old.tools | Where-Object name -eq 'fixture').check.status -eq 'outdated') 'minimum version gate'
[IO.File]::WriteAllText($probeFile, $manifest.Replace('version: 1.10.0',''), $utf8)
$missingVersion = Invoke-WorkspaceAudit @probeParams -CheckTools
Assert-Audit (($missingVersion.tools | Where-Object name -eq 'fixture').check.status -eq 'unknownVersion') 'minimum cannot pass without version'
[IO.File]::WriteAllText($probeList, 'required|skill|fixture', $utf8)
$unversioned = Invoke-WorkspaceAudit @probeParams -CheckTools
$fingerprint = ($unversioned.tools | Where-Object name -eq 'fixture').check.revision
Assert-Audit ($fingerprint -match '^sha256:[0-9a-f]{12}$' -and $unversioned.exitCode -eq 0) 'fingerprint for unversioned skill'
Assert-Audit ($fingerprint -ceq ('sha256:' + (Get-FileHash -LiteralPath $probeFile).Hash.Substring(0,12).ToLowerInvariant())) 'fingerprint matches SHA256'
[IO.File]::WriteAllText($probeFile, $manifest.Replace('name: fixture','name: unexpected'), $utf8)
$broken = Invoke-WorkspaceAudit @probeParams -CheckTools
Assert-Audit ($broken.exitCode -eq 1 -and ($broken.tools | Where-Object name -eq 'fixture').check.status -eq 'failed') 'wrong skill name'
[IO.File]::WriteAllText($probeFile, 'no metadata', $utf8)
Assert-Audit ((Invoke-WorkspaceAudit @probeParams -CheckTools).summary.probesFailed -ge 1) 'missing front matter'
foreach ($invalid in 'optional|command|node|1.not.valid','required|skill|fixture|1.0;echo bad','optional|command|pwsh|1.2.3.4.5') {
    [IO.File]::WriteAllText($probeList, $invalid, $utf8)
    Assert-Audit ((Invoke-WorkspaceAudit @probeParams -CheckTools).problem -eq 'invalidTools') 'invalid minimum must be rejected'
}

$unknown = if ($env:OS -eq 'Windows_NT') { 'cmd' } else { 'sh' }
[IO.File]::WriteAllText($probeList, "required|command|$unknown", $utf8)
$unsupported = Invoke-WorkspaceAudit @probeParams -CheckTools
Assert-Audit (($unsupported.tools | Where-Object name -eq $unknown).check.status -eq 'unsupported' -and $unsupported.exitCode -eq 1) 'custom command cannot opt into arbitrary execution'
Assert-Audit (-not (Test-AuditMinimum '2.0.0-beta.1' '2.0.0')) 'prerelease below its stable release'
Assert-Audit (Test-AuditMinimum '2.56.1.windows.2' '2.56.1.0') 'Git for Windows build suffix'
Assert-Audit (-not (Get-AuditNumericVersion '1.0.0 user@example.invalid')) 'version must not include extra text'
$cache = New-FixtureDirectory (Join-Path $sandbox 'engine cache')
$engine = Join-Path $cache 'impeccable.exe'
$checksums = Join-Path $cache 'checksums.txt'
Assert-Audit ((Get-AuditEngineStatus $engine $checksums '0.1.2' 'windows-x64') -eq 'engineMissing') 'shim version does not prove engine presence'
[IO.File]::WriteAllText($engine,'fixture',$utf8)
$expectedHash = (Get-FileHash -LiteralPath $engine).Hash.ToLowerInvariant()
[IO.File]::WriteAllText($checksums,"0.1.2 impeccable-windows-x64.exe $expectedHash",$utf8)
Assert-Audit ((Get-AuditEngineStatus $engine $checksums '0.1.2' 'windows-x64') -eq 'passed') 'matching offline engine'
Assert-Audit ((Get-AuditEngineStatus $engine $checksums '0.1.3' 'windows-x64') -eq 'engineMismatch') 'different engine release'
[IO.File]::WriteAllText($engine,'changed',$utf8)
Assert-Audit ((Get-AuditEngineStatus $engine $checksums '0.1.2' 'windows-x64') -eq 'engineMismatch') 'engine checksum mismatch'
if ($pythonPath) {
    $scriptCheck = ($active.tools | Where-Object type -eq 'script').check
    Assert-Audit ($scriptCheck.status -eq 'failed') 'zero exit with unrelated output must fail'
}
