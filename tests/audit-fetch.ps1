# Sourced by audit.ps1. The upstream is a second local checkout. No network.
$sourceRepo = New-FixtureDirectory (Join-Path $sandbox 'local upstream')
$clients = New-FixtureDirectory (Join-Path $sandbox 'checkout set')
$client = New-FixtureDirectory (Join-Path $clients 'репо & one')
$firstBundle = Join-Path $sandbox 'initial.bundle'
$newBundle = Join-Path $sandbox 'updated.bundle'
Invoke-FixtureGit $sourceRepo @('init','-q','-b','main')
[IO.File]::WriteAllText((Join-Path $sourceRepo 'README.md'), 'initial', $utf8)
Invoke-FixtureGit $sourceRepo @('add','README.md')
Invoke-FixtureGit $sourceRepo @('commit','-qm','initial')
# Bundles exercise real fetch/ref updates without starting a transport helper
# or relying on a network, an SSH client or the host's credential manager.
Invoke-FixtureGit $sourceRepo @('bundle','create',$firstBundle,'--all')
Invoke-FixtureGit $client @('init','-q','-b','main')
Invoke-FixtureGit $client @('remote','add','team',$firstBundle)
Invoke-FixtureGit $client @('fetch','-q','team','refs/heads/main:refs/remotes/team/main')
Invoke-FixtureGit $client @('checkout','-q','-b','work','--track','team/main')
Invoke-FixtureGit $sourceRepo @('commit','--allow-empty','-qm','new upstream change')
Invoke-FixtureGit $sourceRepo @('tag','unrequested-tag')
Invoke-FixtureGit $sourceRepo @('branch','unrequested-branch')
Invoke-FixtureGit $sourceRepo @('bundle','create',$newBundle,'--all')
Invoke-FixtureGit $client @('remote','set-url','team',$newBundle)
$headBefore = git -C $client rev-parse HEAD
$newHead = git -C $sourceRepo rev-parse HEAD
$readme = Join-Path $client 'README.md'
[IO.File]::WriteAllText($readme, 'staged', $utf8)
Invoke-FixtureGit $client @('add','README.md')
[IO.File]::WriteAllText($readme, 'unstaged', $utf8)
$untracked = Join-Path $client 'untracked.txt'
[IO.File]::WriteAllText($untracked, 'local', $utf8)
$fetchHead = Join-Path $client '.git/FETCH_HEAD'
[IO.File]::WriteAllText($fetchHead, 'original', $utf8)
$clientIndex = Join-Path $client '.git/index'
$indexHash = (Get-FileHash -LiteralPath $clientIndex).Hash
$fetchParams = @{ Root=$client; UserHome=$profileDir; ToolsFile=$list }
$offline = Invoke-WorkspaceAudit @fetchParams
Assert-Audit ($offline.repositories[0].git.fetch -eq 'notRequested' -and $offline.repositories[0].git.behind -eq 0) 'fetch is opt-in'
$preview = Invoke-WorkspaceAudit @fetchParams -Fetch -DryRun
Assert-Audit ($preview.repositories[0].git.fetch -eq 'planned' -and $preview.summary.fetched -eq 0) 'dry-run preview'
Assert-Audit ((git -C $client rev-parse team/main) -eq $headBefore) 'preview fetched upstream changes'
$fresh = Invoke-WorkspaceAudit @fetchParams -Fetch
Assert-Audit ($fresh.fetchRequested -and $fresh.summary.fetched -eq 1 -and $fresh.summary.fetchFailed -eq 0) 'fetch from non-origin remote'
Assert-Audit ($fresh.repositories[0].git.fetch -eq 'fetched' -and $fresh.repositories[0].git.behind -eq 1) 'recompute behind after fetch'
Assert-Audit ((git -C $client rev-parse team/main) -eq $newHead) 'tracking ref updated'
Assert-Audit ((git -C $client rev-parse HEAD) -eq $headBefore) 'local branch unchanged'
Assert-Audit ((Get-FileHash -LiteralPath $clientIndex).Hash -eq $indexHash) 'staged index preserved'
Assert-Audit ([IO.File]::ReadAllText($readme) -eq 'unstaged' -and [IO.File]::ReadAllText($untracked) -eq 'local') 'local files preserved'
Assert-Audit ([IO.File]::ReadAllText($fetchHead) -eq 'original') 'preserve FETCH_HEAD'
Assert-Audit (-not (git -C $client for-each-ref '--format=%(refname)' 'refs/tags' 'refs/remotes/team/unrequested-branch')) 'no unrelated branches or tags'

$noTracking = New-FixtureDirectory (Join-Path $clients 'untracked')
Invoke-FixtureGit $noTracking @('init','-q','-b','main')
$noRemote = Invoke-WorkspaceAudit -Root $noTracking -UserHome $profileDir -ToolsFile $list -Fetch
Assert-Audit ($noRemote.summary.fetchSkipped -eq 1 -and $noRemote.repositories[0].git.fetch -eq 'noUpstream') 'missing upstream is explicit'
$localOnly = Invoke-WorkspaceAudit -Root $linked -UserHome $profileDir -ToolsFile $list -Fetch
Assert-Audit ($localOnly.repositories[0].git.fetch -eq 'localOnly') 'local branch tracking is not a network fetch'

Invoke-FixtureGit $client @('remote','set-url','team',(Join-Path $sandbox 'DO_NOT_ECHO_REMOTE'))
$failure = Invoke-WorkspaceAudit -Root $clients -UserHome $profileDir -ToolsFile $list -Fetch
Assert-Audit ($failure.summary.fetchFailed -eq 1 -and $failure.exitCode -eq 1 -and $failure.repositories.Count -eq 2) 'failed fetch is isolated'
$failedRepo = $failure.repositories | Where-Object name -eq 'репо & one'
Assert-Audit ($failedRepo.git.fetch -eq 'failed' -and $null -eq $failedRepo.git.behind -and $failedRepo.git.dirty) 'no stale counts on failed fetch'
Assert-Audit (($failure | ConvertTo-Json -Depth 9) -notmatch 'DO_NOT_ECHO_REMOTE') 'no remote locations or stderr'
Invoke-FixtureGit $client @('remote','set-url','team',$newBundle)
Invoke-FixtureGit $client @('symbolic-ref','refs/remotes/team/main','refs/heads/work')
$unsafeRef = Invoke-WorkspaceAudit @fetchParams -Fetch
Assert-Audit ($unsafeRef.repositories[0].git.fetch -eq 'invalidTracking' -and (git -C $client rev-parse HEAD) -eq $headBefore) 'refuses a symbolic target'
Invoke-FixtureGit $client @('config','remote.team.fetch','+refs/heads/*:refs/heads/*')
$unsafeMap = Invoke-WorkspaceAudit @fetchParams -Fetch
Assert-Audit ($unsafeMap.summary.fetchFailed -eq 1 -and (git -C $client rev-parse HEAD) -eq $headBefore) 'refuses local branch destinations'

$customSsh = Get-AuditSshCommand 'C:/Windows/System32/OpenSSH/ssh.exe -i "C:/user file" -o IdentitiesOnly=yes'
Assert-Audit ($customSsh.StartsWith('C:/Windows/System32/OpenSSH/ssh.exe ') -and $customSsh.EndsWith('-i "C:/user file" -o IdentitiesOnly=yes')) 'keep configured SSH client and identity arguments'
Assert-Audit ($customSsh.Contains('BatchMode=yes') -and $customSsh.Contains('StrictHostKeyChecking=yes')) 'non-interactive trusted SSH'
Assert-Audit (-not (Get-AuditSshCommand 'ssh && echo unexpected')) 'do not execute compound commands'
Assert-Audit ((Get-AuditFetchError 'Host key verification failed') -eq 'hostKey') 'unknown SSH host'
Assert-Audit ((Get-AuditFetchError 'Identity file missing: No such file or directory') -eq 'identity') 'missing SSH identity'
Assert-Audit ((Get-AuditFetchError 'fatal: Cannot prompt because user interactivity has been disabled.') -eq 'authentication') 'noninteractive authentication'
Assert-Audit ((Get-AuditFetchError 'Could not resolve host: example.invalid') -eq 'network') 'network unavailable'
Assert-Audit ((Get-AuditFetchError 'unknown failure PRIVATE_MARKER') -eq 'other') 'redact unknown errors'
