[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
. (Join-Path $project 'lib/i18n.ps1')
. (Join-Path $project 'lib/workspace-audit.ps1')

$checks = 0
function Assert-Audit {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "Audit test failed: $Message" }
    $script:checks++
}

function Invoke-FixtureGit {
    param([string]$Directory, [string[]]$Arguments)
    & git -C $Directory -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false -c core.hooksPath=.no-hooks @Arguments | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Fixture git failed: $Arguments" }
}

function New-FixtureDirectory {
    param([string]$Path)
    return [IO.Directory]::CreateDirectory($Path).FullName
}

$sandbox = Join-Path ([IO.Path]::GetTempPath()) ('dwm-audit-' + [guid]::NewGuid().ToString('N'))
try {
    $root = New-FixtureDirectory (Join-Path $sandbox 'Projects & проверки ! [1]')
    $profileDir = New-FixtureDirectory (Join-Path $sandbox 'Profile')
    $list = Join-Path $sandbox 'tools.list'
    $entry = Join-Path $project 'audit-workspace.ps1'
    $utf8 = New-Object Text.UTF8Encoding $false
    [IO.File]::WriteAllText($list, "# fixture`noptional|command|dwm-nonexistent-command`nrequired|skill|fixture", $utf8)
    $skill = New-FixtureDirectory (Join-Path $profileDir '.agents/skills/fixture')
    [IO.File]::WriteAllText((Join-Path $skill 'SKILL.md'), 'Fixture', $utf8)
    $params = @{ Root = $root; UserHome = $profileDir; ToolsFile = $list }

    $empty = Invoke-WorkspaceAudit @params
    Assert-Audit ($empty.exitCode -eq 1 -and $empty.repositories.Count -eq 0) 'empty directory must not pass'
    Assert-Audit ($empty.problem -eq 'noRepositories') 'empty directory reason'
    $repo = New-FixtureDirectory (Join-Path $root 'Альфа & beta')
    $other = New-FixtureDirectory (Join-Path $root 'ordinary')
    Invoke-FixtureGit $repo @('init','-q','-b','main')
    [IO.File]::WriteAllText((Join-Path $repo 'README.md'), 'hello', $utf8)
    Invoke-FixtureGit $repo @('add','README.md')
    Invoke-FixtureGit $repo @('commit','-qm','initial')
    $index = Join-Path $repo '.git/index'
    $indexTime = [IO.File]::GetLastWriteTimeUtc($index)
    $initial = Invoke-WorkspaceAudit @params
    Assert-Audit ($initial.exitCode -eq 0 -and $initial.repositories.Count -eq 1) 'only direct repositories'
    $pythonPath = (Read-AuditTools $list $profileDir).Python
    Assert-Audit ($initial.summary.warnings -eq (1 + [int](-not $pythonPath)) -and $initial.summary.errors -eq 0) 'optional command is a warning'
    Assert-Audit ($initial.repositories[0].git.branch -eq 'main' -and $initial.repositories[0].git.dirty -eq $false) 'clean branch'
    Assert-Audit ($initial.repositories[0].docs.status -eq 'notRequested') 'ECC must be opt-in'
    Assert-Audit ($initial.repositories[0].readme -eq $true) 'README discovery'
    Assert-Audit ([IO.File]::GetLastWriteTimeUtc($index) -eq $indexTime) 'Git index was rewritten'
    Assert-Audit ((Invoke-WorkspaceAudit @params -Strict).exitCode -eq 1) 'strict warnings'
    $missing = Invoke-WorkspaceAudit @params -Docs
    Assert-Audit ($missing.exitCode -eq 1 -and $missing.repositories[0].docs.status -eq 'skipped') 'missing ECC cannot pass'
    Assert-Audit ($missing.summary.docsChecked -eq 0) 'skipped ECC must not increase coverage'

    $requiredFile = Join-Path $sandbox 'required.list'
    [IO.File]::WriteAllText($requiredFile, 'required|skill|missing', $utf8)
    $required = Invoke-WorkspaceAudit -Root $root -ToolsFile $requiredFile -UserHome $profileDir
    Assert-Audit ($required.exitCode -eq 1 -and $required.summary.errors -eq 1) 'missing required skill fails'
    Assert-Audit ((Get-AuditCommandStatus '') -eq 'missing') 'missing executable'
    $wrapper = Join-Path $sandbox 'fake.cmd'
    [IO.File]::WriteAllText($wrapper, '', $utf8)
    Assert-Audit ((Get-AuditCommandStatus $wrapper) -eq 'broken') 'empty wrapper'
    if ($env:OS -eq 'Windows_NT') {
        [IO.File]::WriteAllText($wrapper, "@echo off`r`npython -B `"$sandbox\missing.py`" %*", $utf8)
        Assert-Audit ((Get-AuditCommandStatus $wrapper) -eq 'broken') 'stale wrapper target'
        [IO.File]::WriteAllText($wrapper, "@echo off`r`ncall `"$entry`" %*", $utf8)
        Assert-Audit ((Get-AuditCommandStatus $wrapper) -eq 'ok') 'present wrapper target'
    }

    if ($pythonPath) {
        $eccDir = New-FixtureDirectory (Join-Path $profileDir '.codex/skills/docs-governance/scripts')
        $mockEcc = Join-Path $eccDir 'audit-docs.py'
        $fixture = @'
import sys, pathlib
assert sys.argv[1:] == ['--root', str(pathlib.Path(sys.argv[2]).absolute()), '--scope', 'full']
assert (pathlib.Path(sys.argv[2]) / 'README.md').is_file()
assert sys.flags.dont_write_bytecode and sys.flags.ignore_environment and sys.flags.no_site
print('[adr]')
print('  WARN: PRIVATE_FIXTURE')
print('✓ Deterministic audit passed.')
'@
        [IO.File]::WriteAllText($mockEcc, $fixture, $utf8)
        $withDocs = Invoke-WorkspaceAudit @params -Docs
        Assert-Audit ($withDocs.summary.docsChecked -eq 1 -and $withDocs.summary.docsWarnings -eq 1 -and $withDocs.exitCode -eq 0) 'installed ECC integration'
        Assert-Audit ($withDocs.repositories[0].docs.findings[0].section -eq 'adr') 'identify ECC section'
        Assert-Audit (($withDocs | ConvertTo-Json -Depth 9) -notmatch 'PRIVATE_FIXTURE') 'no raw findings in report'
        [IO.File]::WriteAllText($mockEcc, "import sys`nprint('PRIVATE_STDERR',file=sys.stderr)", $utf8)
        $crash = Invoke-WorkspaceAudit @params -Docs
        Assert-Audit ($crash.exitCode -eq 1 -and $crash.repositories[0].docs.status -eq 'error' -and $crash.summary.docsChecked -eq 0) 'stderr must not pass'
        Assert-Audit (($crash | ConvertTo-Json -Depth 9) -notmatch 'PRIVATE_STDERR') 'stderr must not leak'
        $timeout = Invoke-AuditProcess $pythonPath @('-E','-S','-B','-c','import time; time.sleep(10)') 1
        Assert-Audit $timeout.timeout 'bounded subprocess timeout'
    }

    [IO.File]::WriteAllText((Join-Path $repo 'do-not-print-this.env'), 'DO_NOT_PRINT', $utf8)
    $single = Invoke-WorkspaceAudit -Root $repo -ToolsFile $list -UserHome $profileDir
    Assert-Audit ($single.summary.dirty -eq 1 -and $single.repositories[0].git.dirty) 'single repo with untracked files'
    Assert-Audit (($single | ConvertTo-Json -Depth 9) -notmatch 'DO_NOT_PRINT|do-not-print') 'no untracked names or contents'
    Assert-Audit ((Get-AuditGitStatus $repo '').status -eq 'unavailable') 'missing Git'
    Invoke-FixtureGit $repo @('branch','tracking')
    Invoke-FixtureGit $repo @('branch','--set-upstream-to=tracking','main')
    Invoke-FixtureGit $repo @('commit','--allow-empty','-qm','ahead')
    $ahead = Invoke-WorkspaceAudit -Root $repo -ToolsFile $list -UserHome $profileDir
    Assert-Audit ($ahead.summary.ahead -eq 1 -and $ahead.repositories[0].status -eq 'ok') 'local commits are informational'
    Invoke-FixtureGit $repo @('branch','--set-upstream-to=main','tracking')
    $linked = Join-Path $root 'linked checkout'
    Invoke-FixtureGit $repo @('worktree','add','-q',$linked,'tracking')
    $behind = Invoke-WorkspaceAudit -Root $linked -ToolsFile $list -UserHome $profileDir -Strict
    Assert-Audit ($behind.summary.behind -eq 1 -and $behind.repositories[0].status -eq 'warning' -and $behind.exitCode -eq 1) 'behind local upstream'
    $priorGitDir = $env:GIT_DIR
    try {
        $env:GIT_DIR = Join-Path $repo '.git'
        $isolated = Invoke-WorkspaceAudit -Root $linked -ToolsFile $list -UserHome $profileDir
        Assert-Audit ($isolated.repositories[0].git.branch -eq 'tracking') 'inherited Git context must not redirect audit'
    } finally { $env:GIT_DIR = $priorGitDir }
    $invalid = New-FixtureDirectory (Join-Path $root 'broken')
    [void](New-FixtureDirectory (Join-Path $invalid '.git'))
    $mixed = Invoke-WorkspaceAudit @params
    Assert-Audit ($mixed.repositories.Count -eq 3 -and $mixed.exitCode -eq 1) 'broken checkout must not abort siblings'
    Assert-Audit (($mixed.repositories | Where-Object name -eq 'linked checkout').git.status -eq 'ok') 'worktree .git file'
    Assert-Audit (($mixed.repositories | Where-Object name -eq 'broken').git.status -eq 'invalid') 'invalid .git directory'
    # Windows PowerShell 5.1 resolves New-Item -Target as a wildcard path.
    # Keep this fixture separate from the checkout with literal square brackets.
    $linkRoot = New-FixtureDirectory (Join-Path $sandbox 'links')
    $childLink = Join-Path $linkRoot 'alias'
    $linkType = if ($env:OS -eq 'Windows_NT') { 'Junction' } else { 'SymbolicLink' }
    try {
        $created = $false
        try {
            [void](New-Item -ItemType $linkType -Path $childLink -Target $profileDir -ErrorAction Stop)
            $created = $true
        } catch [System.UnauthorizedAccessException], [ComponentModel.Win32Exception] {
            if ($_.Exception -is [ComponentModel.Win32Exception] -and $_.Exception.NativeErrorCode -ne 5) { throw }
            Write-Host "[validate] Host denied $linkType creation. Link checks skipped."
        }
        if ($created) {
            $links = Invoke-WorkspaceAudit -Root $linkRoot -ToolsFile $list -UserHome $profileDir
            Assert-Audit ($links.repositories.Count -eq 0 -and $links.skippedDirectories -contains 'alias') 'no traversal of child links'
            $linkedRoot = Invoke-WorkspaceAudit -Root $childLink -ToolsFile $list -UserHome $profileDir
            Assert-Audit ($linkedRoot.problem -eq 'invalidRoot') 'reject linked root'
        }
    } finally {
        if ([IO.Directory]::Exists($childLink)) { [IO.Directory]::Delete($childLink, $false) }
    }
    $filtered = Join-Path $repo '.gitattributes'
    [IO.File]::WriteAllText($filtered, "README.md filter=fixture`n", $utf8)
    $filteredReport = Invoke-WorkspaceAudit -Root $repo -ToolsFile $list -UserHome $profileDir
    Assert-Audit ($filteredReport.repositories[0].git.status -eq 'filtered' -and $null -eq $filteredReport.repositories[0].git.dirty) 'filtered checkout is not silently clean'

    $diverged = ConvertFrom-AuditGitStatus "# branch.oid abc`n# branch.head main`n# branch.upstream origin/main`n# branch.ab +2 -3`nu UU N... file"
    Assert-Audit ($diverged.ahead -eq 2 -and $diverged.behind -eq 3 -and $diverged.conflicts -eq 1 -and $diverged.dirty) 'Git counts'
    $unborn = ConvertFrom-AuditGitStatus "# branch.oid (initial)`n# branch.head test`n"
    Assert-Audit ($unborn.branch -eq 'test' -and $null -eq $unborn.behind) 'no upstream is unknown, not behind by zero'
    Assert-Audit ((ConvertFrom-AuditGitStatus '').status -eq 'invalid') 'empty Git output'

    $pass = '✓ Deterministic audit passed. Review warnings manually, then continue to semantic audit.'
    $fail = '✗ Deterministic audit failed with 1 issue(s). Fix integrity errors before semantic review.'
    $doc = ConvertFrom-AuditDocsResult 0 "  INFO: Optional sources not present`n$pass`n"
    Assert-Audit ($doc.status -eq 'passed' -and $doc.warnings -eq 0 -and $doc.errors -eq 0) 'INFO is not a warning'
    $doc = ConvertFrom-AuditDocsResult 0 "[adr]`n  WARN: review`n$pass"
    Assert-Audit ($doc.status -eq 'warning' -and $doc.warnings -eq 1) 'ECC warning with exit zero'
    $doc = ConvertFrom-AuditDocsResult 1 "  ✗ broken`n  WARN: review`n$fail"
    Assert-Audit ($doc.status -eq 'failed' -and $doc.errors -eq 1 -and $doc.warnings -eq 1) 'ECC failure counts exclude summary'
    Assert-Audit ($doc.findings[0].section -eq 'other' -and $doc.findings[0].warnings -eq 1) 'unscoped findings'
    $doc = ConvertFrom-AuditDocsResult 1 "[adr]`n  WARN: one`n[artifacts]`n  ✗ broken`n$fail"
    Assert-Audit ($doc.findings.Count -eq 2 -and $doc.findings[1].errors -eq 1) 'multiple ECC sections'
    Assert-Audit ((ConvertFrom-AuditDocsResult 1 $fail).status -eq 'error') 'mismatched failure count'
    Assert-Audit ((ConvertFrom-AuditDocsResult 1 'Traceback').status -eq 'error') 'crashed ECC'
    Assert-Audit ((ConvertFrom-AuditDocsResult 0 '').status -eq 'error') 'missing success footer'
    Assert-Audit ((ConvertFrom-AuditDocsResult 2 $pass).status -eq 'error') 'inconsistent ECC exit'
    Assert-Audit ((ConvertFrom-AuditDocsResult 0 "  ✗ broken`n$pass").status -eq 'error') 'inconsistent success footer'

    $badList = Join-Path $sandbox 'bad.list'
    foreach ($row in @('optional|command|tool && echo BAD','required|skill|../bad',"optional|command|two`nrequired|command|TWO",'broken','optional|command|git')) {
        [IO.File]::WriteAllText($badList, $row, $utf8)
        $bad = Invoke-WorkspaceAudit -Root $repo -ToolsFile $badList -UserHome $profileDir
        Assert-Audit ($bad.exitCode -eq 2 -and $bad.problem -eq 'invalidTools') "invalid config $row"
    }

    $jsonText = & $entry -Root $linked -Json
    $code = $LASTEXITCODE
    $json = ($jsonText -join "`n") | ConvertFrom-Json
    Assert-Audit ($code -eq $json.exitCode -and $json.schemaVersion -eq 1 -and $json.repositories.Count -eq 1) 'PS JSON contract'
    Assert-Audit ($json.toolVersion -eq (Get-Content -LiteralPath (Join-Path $project 'VERSION') -Raw).Trim()) 'report version matches project'
    Assert-Audit ($null -ne $json.startedAtUtc -and ([datetime]$json.startedAtUtc).ToUniversalTime() -gt [DateTime]::UtcNow.AddMinutes(-5)) 'report timestamp'
    $custom = (& $entry -Root $linked -ToolsFile $requiredFile -Language en) -join "`n"
    Assert-Audit ($LASTEXITCODE -eq 1 -and $custom.Contains('[ERROR] Skill missing') -and $custom.Contains('Repositories')) 'custom tools file and English report'
    $human = (& $entry -Root $linked -Language ru) -join "`n"
    Assert-Audit ($human.Contains('Репозитории') -and $human.Contains('linked checkout')) 'localized human output'
    Assert-Audit ($human.Contains('[private-inventory]')) 'identify human audit output as private'
    $badRoot = (& $entry -Root (Join-Path $sandbox 'missing') -Json) | ConvertFrom-Json
    Assert-Audit ($LASTEXITCODE -eq 2 -and $badRoot.problem -eq 'invalidRoot') 'nonexistent root'

    . (Join-Path $PSScriptRoot 'audit-probes.ps1')
    . (Join-Path $PSScriptRoot 'audit-fetch.ps1')
    . (Join-Path $PSScriptRoot 'audit-remotes.ps1')
    . (Join-Path $PSScriptRoot 'privacy.ps1')

    if ($env:OS -eq 'Windows_NT') {
        $launcher = Join-Path $project 'maintain-dev-workstation.cmd'
        $logDir = Join-Path $project 'logs'
        $beforeLogs = @(Get-ChildItem -LiteralPath $logDir -Filter 'maintain_*.log' -ErrorAction SilentlyContinue).Count
        $jsonText = & $launcher --language en --audit --root $linked --json --json
        $code = $LASTEXITCODE
        $cli = ($jsonText -join "`n") | ConvertFrom-Json
        Assert-Audit ($code -eq $cli.exitCode -and $cli.repositories.Count -eq 1 -and $cli.repositories[0].name -eq 'linked checkout' -and $cli.root -eq $linked) 'CMD dispatch with special path'
        $cliStrict = (& $launcher --audit --root "$linked\" --strict --json) | ConvertFrom-Json
        Assert-Audit ($LASTEXITCODE -eq 1 -and $cliStrict.strict -and $cliStrict.summary.behind -eq 1) 'strict exit and trailing backslash'
        $cliPlan = (& $launcher --audit --root $client --fetch --check-remotes --check-tools --dry-run --json) | ConvertFrom-Json
        Assert-Audit ($cliPlan.fetchRequested -and $cliPlan.toolChecksRequested -and $cliPlan.dryRun -and $cliPlan.summary.probesPassed -eq 0) 'forward audit preview flags'
        Assert-Audit ($cliPlan.remoteChecksRequested -and $cliPlan.summary.remoteChecks.planned -eq 1) 'forward remote preview'
        $reject = & $launcher --check-remotes --dry-run
        Assert-Audit ($LASTEXITCODE -eq 2 -and ($reject -join '') -notmatch 'maintain_.*\.log') 'remote check requires audit'
        foreach ($arguments in @(@('--audit','--with-openclaw'),@('--skip-npm','--audit'),@('--docs','--dry-run'),@('--audit','--root'),@('--audit','--root','--json'),@('--audit','--root','.','--root','..'),@('--root','.','--dry-run'),@('--fetch','--dry-run'),@('--check-tools','--dry-run'))) {
            $output = & $launcher @arguments
            Assert-Audit ($LASTEXITCODE -eq 2 -and ($output -join '') -notmatch 'maintain_.*\.log') "invalid audit argument combination $arguments"
        }
        Assert-Audit (@(Get-ChildItem -LiteralPath $logDir -Filter 'maintain_*.log' -ErrorAction SilentlyContinue).Count -eq $beforeLogs) 'audit should not create maintenance logs'
    }
    Write-Host "[validate] Workspace audit passed ($checks assertions)."
} finally {
    if ((Test-Path -LiteralPath $sandbox) -and ([IO.Path]::GetFileName($sandbox) -match '^dwm-audit-[a-f0-9]{32}$') -and
        ([IO.Path]::GetDirectoryName($sandbox) -eq [IO.Path]::GetTempPath().TrimEnd('\','/'))) {
        Remove-Item -LiteralPath $sandbox -Recurse -Force
    }
}
