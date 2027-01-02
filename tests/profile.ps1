[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$entryPoint = Join-Path $project 'developer-profile.ps1'
$utf8 = New-Object Text.UTF8Encoding $false
$checks = 0

function Assert-Profile {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "Profile test failed: $Message" }
    $script:checks++
}

function Write-FixtureText {
    param([string]$Path, [string]$Body)
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path,$Body,$utf8)
}

function Invoke-ProfileGit {
    param([string]$Path, [string[]]$Arguments)
    & git -C $Path -c user.name=Fixture -c user.email=fixture@example.invalid -c commit.gpgSign=false -c core.hooksPath=.no-hooks @Arguments | Out-Null
    if ($LASTEXITCODE) { throw 'Fixture Git failed' }
}

$tempRoot = [IO.Path]::GetTempPath()
if ($IsMacOS -and $tempRoot -match '^/(var|tmp)/') { $tempRoot = '/private' + $tempRoot }
$sandbox = Join-Path $tempRoot ('dwm-profile-' + [guid]::NewGuid().ToString('N'))
try {
    $root = Join-Path $sandbox 'Projects & tools ! [1]'
    $userDir = Join-Path $sandbox 'Home'
    $folder = Join-Path $sandbox 'Outside Git'
    $saved = Join-Path $folder 'developer-profile.json'
    $previous = Join-Path $folder 'developer-profile.previous.json'
    $sourceFile = Join-Path $folder 'developer-profile.sources.json'
    $list = Join-Path $sandbox 'audit.list'
    $repo = Join-Path $root 'demo project'
    $extra = Join-Path $userDir 'Sources/experiment'
    foreach ($path in $repo,$extra) {
        Write-FixtureText (Join-Path $path 'README.md') 'fixture text'
        Invoke-ProfileGit $path @('init','-q','-b','main')
        Invoke-ProfileGit $path @('add','README.md')
        Invoke-ProfileGit $path @('commit','-qm','initial')
    }
    Invoke-ProfileGit $repo @('remote','add','origin',('https://PRIVATE_FIXTURE:pass' + '@example.invalid/sample.git'))
    Invoke-ProfileGit $extra @('remote','add','origin','https://github.com/example/demo.git')
    Invoke-ProfileGit $extra @('update-ref','refs/snapshots/sample','HEAD')
    Write-FixtureText $list 'optional|command|fixture-not-installed'
    $skill = Join-Path $userDir '.agents/skills/demo/SKILL.md'
    Write-FixtureText $skill 'PRIVATE_FIXTURE skill contents'
    Write-FixtureText (Join-Path $userDir '.cursor/skills/demo/SKILL.md') 'second copy'
    Write-FixtureText (Join-Path $userDir '.agents/skills/demo/subskills/charts/SKILL.md') 'subskill'
    Write-FixtureText (Join-Path $userDir '.local/bin/local-test.cmd') '@echo PRIVATE_FIXTURE'
    Write-FixtureText (Join-Path $userDir '.cursor/mcp.json') '{"mcpServers":{"fixture":{"env":{"TOKEN":"PRIVATE_FIXTURE"},"url":"https://example.invalid"}}}'
    Write-FixtureText (Join-Path $userDir '.codex/config.toml') @'
[mcp_servers.demo-server]
args = ["PRIVATE_FIXTURE"]
[mcp_servers.demo-server.env]
TOKEN = "PRIVATE_FIXTURE"
[plugins."demo@provider"]
enabled = true
[plugins."disabled@provider"]
enabled = false
'@
    Write-FixtureText (Join-Path $userDir '.vscode/extensions/extensions.json') '[{"identifier":{"id":"example.demo"},"version":"2.1.0","location":"PRIVATE_FIXTURE"}]'
    Write-FixtureText (Join-Path $userDir '.cursor/extensions/extensions.json') '[]'
    Write-FixtureText (Join-Path $userDir 'AppData/Local/Programs/cursor/Cursor.exe') 'PRIVATE_FIXTURE'
    Write-FixtureText (Join-Path $userDir 'AppData/Local/Programs/other/NotDevelopment.exe') 'PRIVATE_FIXTURE'
    Write-FixtureText (Join-Path $userDir 'AppData/Roaming/npm/node_modules/@scope/demo/package.json') '{"name":"@scope/demo","version":"1.0.0","description":"PRIVATE_FIXTURE"}'
    Write-FixtureText (Join-Path $userDir '.local/node-global/package.json') '{"dependencies":{"demo":"file:PRIVATE_FIXTURE"}}'
    Write-FixtureText (Join-Path $userDir '.local/node-global/node_modules/demo/package.json') '{"name":"demo","version":"1.2.3"}'
    Write-FixtureText (Join-Path $userDir '.local/venvs/demo/Lib/site-packages/sample_pkg-1.0.0.dist-info/REQUESTED') ''
    Write-FixtureText (Join-Path $userDir 'AppData/Roaming/Python/Python310/site-packages/own_pkg-3.1.dist-info/REQUESTED') ''
    Write-FixtureText (Join-Path $userDir 'AppData/Roaming/Python/Python310/site-packages/hidden_dep-0.1.dist-info/METADATA') 'PRIVATE_FIXTURE'
    Write-FixtureText (Join-Path $userDir '.ssh/config') 'PRIVATE_FIXTURE'
    Write-FixtureText (Join-Path $repo '.env') 'PRIVATE_FIXTURE'
    $arguments = @{Root=$root; ProfileDirectory=$folder; UserHome=$userDir; ToolsFile=$list}
    . (Join-Path $project 'lib/developer-profile.ps1')
    $preview = Invoke-DeveloperProfile @arguments -Action save -DryRun
    Assert-Profile ($preview.exitCode -eq 0 -and $preview.status -eq 'preview' -and -not [IO.Directory]::Exists($folder)) 'preview cannot create a directory'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action check).problem -eq 'notFound') 'no implicit creation on check'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action update).problem -eq 'notFound') 'update requires an existing profile'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action show -DryRun).problem -eq 'invalidAction') 'no preview of saved data'
    $prefs = @{developerProfileSources=1; roots=@{other='Sources'}; refs=@{other='refs/snapshots/'}; commands=@{'local-test'='repo:demo'}} | ConvertTo-Json
    Write-FixtureText $sourceFile $prefs
    $first = Invoke-DeveloperProfile @arguments -Action save
    Assert-Profile ($first.exitCode -eq 0 -and $first.status -eq 'saved' -and [IO.File]::Exists($saved)) 'first save'
    $raw = [IO.File]::ReadAllText($saved)
    $snapshot = $raw | ConvertFrom-Json
    Assert-Profile ($snapshot.developerProfileVersion -eq 1 -and $snapshot.entries.Count -gt 9) 'versioned profile'
    Assert-Profile ($raw -notmatch 'PRIVATE_FIXTURE|https?://|example\.invalid|fixture-not-installed|\.ssh|\.env|dwm-profile-') 'no secrets, remote URLs, raw args, absolute paths or missing tools'
    Assert-Profile (($first | ConvertTo-Json -Depth 6) -notmatch 'demo project|PRIVATE_FIXTURE') 'only counts on save'
    $items = $snapshot.entries
    Assert-Profile (@($items | Where-Object type -eq 'repository').Count -eq 2) 'extra workspace'
    Assert-Profile (($items | Where-Object name -eq 'demo project').source -eq 'manual') 'credentials in a remote are never retained'
    $extraRepo = $items | Where-Object name -eq 'experiment'
    Assert-Profile ($extraRepo.source -ceq 'github:example/demo' -and $extraRepo.branch -eq 'main' -and $extraRepo.version -match '^[a-f0-9]{40,64}$') 'GitHub shorthand and exact checkout'
    Assert-Profile (@($items | Where-Object { $_.type -eq 'ref' -and $_.name -eq 'sample' }).Count -eq 1) 'pinned local refs'
    Assert-Profile (@($items | Where-Object type -eq 'skill').Count -eq 3) 'identical skill names in different hosts and nested subskills'
    Assert-Profile (($items | Where-Object name -eq 'local-test').source -eq 'repo:demo') 'local launcher source without execution'
    Assert-Profile (@($items | Where-Object type -eq 'mcp').Count -eq 2) 'only MCP names'
    Assert-Profile (@($items | Where-Object type -eq 'plugin').Count -eq 1) 'only enabled plugins'
    Assert-Profile (($items | Where-Object name -eq 'example.demo').version -eq '2.1.0') 'extension ID and version'
    Assert-Profile (@($items | Where-Object { $_.type -eq 'application' -and $_.source -eq 'winget:Anysphere.Cursor' }).Count -eq 1) 'detect supported desktop applications without starting them'
    Assert-Profile ($raw -notmatch 'NotDevelopment') 'do not inventory unrelated software'
    Assert-Profile (($items | Where-Object name -eq '@scope/demo').version -eq '1.0.0') 'scoped npm package'
    Assert-Profile (@($items | Where-Object { $_.type -eq 'npm' -and $_.version -eq '1.2.3' }).Count -eq 1) 'direct npm dependency version from installed manifest'
    Assert-Profile (@($items | Where-Object { $_.type -eq 'python' -and $_.name -eq 'sample_pkg' }).Count -eq 1) 'explicit Python distribution'
    Assert-Profile (($items | Where-Object name -eq 'own_pkg').scope -eq 'user/Python310' -and $raw -notmatch 'hidden_dep') 'direct user Python packages only'
    $cleanRoot = Join-Path $sandbox 'Empty'
    [void][IO.Directory]::CreateDirectory($cleanRoot)
    $migration = $arguments.Clone()
    $migration.Root = $cleanRoot
    $migration.UserHome = $cleanRoot
    $restore = Invoke-DeveloperProfile @migration -Action check
    Assert-Profile ($restore.exitCode -eq 1 -and $restore.status -eq 'different') 'empty workspace produces a restore plan'
    $missing = @($restore.differences | Where-Object change -eq 'missing')
    Assert-Profile (@($missing | Where-Object { $_.expected.type -eq 'repository' }).Count -eq 2) 'missing primary and extra roots'
    Assert-Profile (@($missing | Where-Object { $_.expected.source -ceq 'github:example/demo' }).Count -eq 1) 'missing repository retains a safe source hint'
    Assert-Profile ([IO.File]::ReadAllText($saved) -ceq $raw -and [IO.Directory]::GetFileSystemEntries($cleanRoot).Count -eq 0) 'no implicit installs or files on target'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action save).problem -eq 'exists') 'save cannot overwrite'
    $same = Invoke-DeveloperProfile @arguments -Action check
    Assert-Profile ($same.exitCode -eq 0 -and $same.differences.Count -eq 0) 'round trip has no drift'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action update).status -eq 'unchanged' -and -not [IO.File]::Exists($previous)) 'unchanged update preserves timestamp'
    Write-FixtureText $skill 'new skill contents'
    [IO.File]::Delete((Join-Path $userDir '.cursor/skills/demo/SKILL.md'))
    Write-FixtureText (Join-Path $userDir '.agents/skills/added/SKILL.md') 'new'
    $delta = Invoke-DeveloperProfile @arguments -Action check
    Assert-Profile ($delta.exitCode -eq 1 -and $delta.differences.Count -eq 3) 'drift reported'
    foreach ($change in 'added','missing','changed') {
        Assert-Profile (@($delta.differences | Where-Object change -eq $change).Count -eq 1) "one $change"
    }
    Assert-Profile ([IO.File]::ReadAllText($saved) -ceq $raw) 'check is read only'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action update -DryRun).status -eq 'preview' -and [IO.File]::ReadAllText($saved) -ceq $raw) 'preview preserves baseline'
    $updated = Invoke-DeveloperProfile @arguments -Action update
    Assert-Profile ($updated.status -eq 'updated' -and [IO.File]::ReadAllText($previous) -ceq $raw) 'atomic update with previous version'
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action check).exitCode -eq 0) 'updated comparison'
    $after = [IO.File]::ReadAllText($saved)
    $badRoot = $arguments.Clone()
    $badRoot.Root = $list
    Assert-Profile ((Invoke-DeveloperProfile @badRoot -Action update).exitCode -eq 2 -and [IO.File]::ReadAllText($saved) -ceq $after) 'reject file instead of directory and preserve baseline'
    Assert-Profile ((Invoke-DeveloperProfile @migration -Action update).exitCode -eq 2 -and [IO.File]::ReadAllText($saved) -ceq $after) 'missing configured roots cannot replace the profile'
    $unborn = Join-Path $sandbox 'fresh'
    [void][IO.Directory]::CreateDirectory($unborn)
    Invoke-ProfileGit $unborn @('init','-q','-b','main')
    $newRepo = Get-ProfileRepository (Find-AuditApplication git) $unborn fresh
    Assert-Profile ($newRepo.branch -eq 'main' -and -not $newRepo.version -and $newRepo.source -eq 'local') 'store an unborn repository without pretending it has a commit'
    $changes = @(Compare-ProfileInventory @($extraRepo) @((Get-ProfileEntry repository other experiment $extraRepo.version 'github:example/demo' alt)))
    Assert-Profile ($changes.Count -eq 1 -and $changes[0].change -eq 'changed') 'branch-only drift'
    $changes = @(Compare-ProfileInventory @($extraRepo) @((Get-ProfileEntry repository other experiment $extraRepo.version manual main)))
    Assert-Profile ($changes.Count -eq 1 -and $changes[0].change -eq 'changed') 'source-only drift'
    $otherDir = Join-Path $repo 'private'
    $unsafe = Invoke-DeveloperProfile -Action save -Root $root -ProfileDirectory $otherDir -ToolsFile $list -UserHome $userDir
    Assert-Profile ($unsafe.problem -eq 'unsafePath' -and -not [IO.Directory]::Exists($otherDir)) 'refuse a directory inside a checkout'
    $helper = Join-Path $sandbox 'check-link'
    $kind = if ($env:OS -eq 'Windows_NT') { 'Junction' } else { 'SymbolicLink' }
    try {
        try {
            [void](New-Item -ItemType $kind -Path $helper -Target $folder -ErrorAction Stop)
        } catch [System.UnauthorizedAccessException], [ComponentModel.Win32Exception] {
            Write-Information '[validate] Profile link test skipped because the host denied link creation.' -InformationAction Continue
        }
        if ([IO.Directory]::Exists($helper)) {
            $badLink = Invoke-DeveloperProfile -Action show -ProfileDirectory $helper
            Assert-Profile ($badLink.problem -eq 'unsafePath') 'no junction or symlink storage'
            $linkedSkill = Join-Path $userDir '.agents/skills/alias'
            $externalSkill = Join-Path $extra 'skills/pack'
            Write-FixtureText (Join-Path $externalSkill 'SKILL.md') 'PRIVATE_FIXTURE'
            try {
                [void](New-Item -ItemType $kind -Path $linkedSkill -Target $externalSkill -ErrorAction Stop)
                $aliased = @(Get-ProfileSkill $userDir @{other=(Join-Path $userDir 'Sources')} | Where-Object name -eq 'alias')
                Assert-Profile ($aliased.Count -eq 1 -and $aliased[0].source -eq 'other:experiment/skills/pack') 'skill source is relative to the registered workspace'
            } finally {
                if ([IO.Directory]::Exists($linkedSkill)) { [IO.Directory]::Delete($linkedSkill,$false) }
            }
        }
    } finally {
        if ([IO.Directory]::Exists($helper)) { [IO.Directory]::Delete($helper,$false) }
    }
    Write-FixtureText $sourceFile (@{developerProfileSources=1; commands=@{demo='repo:name & echo PRIVATE_FIXTURE'}} | ConvertTo-Json)
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action check).problem -eq 'invalidSources') 'source hints are data, never shell commands'
    Write-FixtureText $sourceFile (@{developerProfileSources=1; roots=@{test='../escape'}} | ConvertTo-Json)
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action update).problem -eq 'invalidSources') 'no parent traversal'
    Write-FixtureText $sourceFile $prefs
    Write-FixtureText (Join-Path $userDir '.cursor/mcp.json') '{PRIVATE_FIXTURE'
    $bad = Invoke-DeveloperProfile @arguments -Action update
    Assert-Profile ($bad.exitCode -eq 2 -and [IO.File]::ReadAllText($saved) -ceq $after -and ($bad | ConvertTo-Json) -notmatch 'PRIVATE_FIXTURE') 'incomplete scans fail closed'
    $display = & $entryPoint -Action show -ProfileDirectory $folder -Language en
    Assert-Profile ($display[0] -eq '[private-inventory]') 'identify human profile output as private'
    Assert-Profile ($LASTEXITCODE -eq 0 -and ($display -join ' ') -match 'example.demo') 'offline listing without rescanning'
    $localized = (& $entryPoint -Action show -ProfileDirectory $folder -Language ru) -join ' '
    Assert-Profile ($LASTEXITCODE -eq 0 -and $localized -match 'example.demo' -and $localized -notmatch 'profile\.|Saved developer profile') 'localized profile output'
    $listed = (& $entryPoint -Action show -ProfileDirectory $folder -Json) | ConvertFrom-Json
    Assert-Profile ($listed.exitCode -eq 0 -and $listed.profile.entries.Count -eq $items.Count) 'complete saved inventory as JSON'
    if ($env:OS -eq 'Windows_NT') {
        $direct = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $entryPoint -Action show -ProfileDirectory $folder -Json
        Assert-Profile ($LASTEXITCODE -eq 0 -and ($direct | ConvertFrom-Json).profile.entries.Count -eq $items.Count) 'direct Windows PowerShell -File without -Root'
    }
    $dup = $after | ConvertFrom-Json
    $dup.entries += $dup.entries[0]
    Write-FixtureText $saved ($dup | ConvertTo-Json -Depth 6)
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action show).problem -eq 'invalidProfile') 'reject duplicate IDs before comparison'
    Write-FixtureText $saved (@{developerProfileVersion=2; entries=@()} | ConvertTo-Json)
    Assert-Profile ((Invoke-DeveloperProfile @arguments -Action show).problem -eq 'invalidProfile') 'reject unknown schema'
    Write-FixtureText $saved '{PRIVATE_FIXTURE'
    $problem = & $entryPoint -Action show -ProfileDirectory $folder -Json
    Assert-Profile ($LASTEXITCODE -eq 2 -and ($problem | ConvertFrom-Json).problem -eq 'invalidProfile' -and ($problem -join '') -notmatch 'PRIVATE_FIXTURE') 'redacted error JSON'
    if ($env:OS -eq 'Windows_NT') {
        $launcher = Join-Path $project 'maintain-dev-workstation.cmd'
        $plan = & $launcher --profile save --dry-run --root $repo --json
        Assert-Profile ($LASTEXITCODE -eq 0 -and ($plan | ConvertFrom-Json).status -eq 'preview') 'CMD preview dispatch'
        foreach ($argsList in @(@('--profile','oops'),@('--audit','--profile','show'),@('--profile','save','--fetch'),@('--profile','show','--with-cursor'),@('--profile','save','--profile','show'),@('--profile','check','--dry-run'))) {
            $null = & $launcher @argsList
            Assert-Profile ($LASTEXITCODE -eq 2) "reject invalid profile arguments $argsList"
        }
    }
    Write-Information "[validate] Developer profile passed ($checks assertions)." -InformationAction Continue
} finally {
    if ([IO.Directory]::Exists($sandbox) -and [IO.Path]::GetFileName($sandbox) -match '^dwm-profile-[a-f0-9]{32}$' -and
        [IO.Path]::GetDirectoryName($sandbox) -eq $tempRoot.TrimEnd('\','/')) {
        Remove-Item -LiteralPath $sandbox -Recurse -Force
    }
}
