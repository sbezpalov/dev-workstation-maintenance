# Sourced by audit.ps1. Bundles exercise Git's transport without a network or server.
$mirror = New-FixtureDirectory (Join-Path $sandbox 'remote checks')
$remoteList = Join-Path $sandbox 'remote-tools.list'
[IO.File]::WriteAllText($remoteList, 'required|skill|fixture', $utf8)
$remoteParams = @{ Root=$mirror; UserHome=$profileDir; ToolsFile=$remoteList }
Invoke-FixtureGit $mirror @('init','-q','-b','main')
$none = Invoke-WorkspaceAudit @remoteParams -CheckRemotes
Assert-Audit ($none.repositories[0].git.remoteCheck.status -eq 'none' -and $none.summary.remoteChecks.total -eq 0) 'local-only repository is explicit'
Invoke-FixtureGit $mirror @('remote','add','team',$newBundle)
Invoke-FixtureGit $mirror @('fetch','-q','--no-tags','team')
Invoke-FixtureGit $mirror @('checkout','-q','-b','work','--track','team/main')
Invoke-FixtureGit $mirror @('branch','legacy',$headBefore)
Invoke-FixtureGit $mirror @('symbolic-ref','refs/remotes/team/HEAD','refs/remotes/team/main')
Invoke-FixtureGit $mirror @('remote','set-url','--push','team',('https://DO_NOT_ECHO_PUSH' + '@example.invalid/write'))
$refsFormat = '--format=%(refname) %(objectname) %(symref)'
$before = (git -C $mirror for-each-ref $refsFormat) -join "`n"
$unchanged = Invoke-WorkspaceAudit @remoteParams
Assert-Audit (-not $unchanged.remoteChecksRequested -and -not $unchanged.repositories[0].git.remoteCheck) 'remote checks are opt-in'
$scan = Invoke-WorkspaceAudit @remoteParams -CheckRemotes
$details = $scan.repositories[0].git.remoteCheck
$counts = $scan.summary.remoteChecks
Assert-Audit ($scan.remoteChecksRequested -and $details.status -eq 'ok' -and $counts.checked -eq 1 -and $counts.failed -eq 0) 'successful non-origin check'
Assert-Audit ($counts.serverBranches -eq 2 -and $counts.matched -eq 2 -and $counts.localBranches -eq 2) 'count branches, exclude tags and HEAD'
Assert-Audit ($details.remotes[0].pushDiffers -and $details.remotes[0].name -eq 'team') 'a separate push URL is reported without contacting it'
Assert-Audit (($details.branches | Where-Object name -eq 'legacy').status -eq 'contained') 'local branch included in a verified remote tip'
Assert-Audit (($details.branches | Where-Object name -eq 'work').status -eq 'synced') 'local and remote branch names may differ'
Assert-Audit (((git -C $mirror for-each-ref $refsFormat) -join "`n") -ceq $before) 'read-only check did not update refs'
Assert-Audit (($scan | ConvertTo-Json -Depth 9) -notmatch 'DO_NOT_ECHO_PUSH|updated\.bundle|example\.invalid') 'URLs and credentials never appear'

# The checked out branch is current while a second ref differs and a third is stale.
Invoke-FixtureGit $mirror @('update-ref','refs/remotes/team/unrequested-branch',$headBefore)
Invoke-FixtureGit $mirror @('update-ref','refs/remotes/team/gone',$headBefore)
Invoke-FixtureGit $mirror @('branch','--track','old','team/gone')
Invoke-FixtureGit $mirror @('branch','--track','side','team/unrequested-branch')
$readOnlyHead = Join-Path $mirror '.git/FETCH_HEAD'
$originalHead = (Get-FileHash -LiteralPath $readOnlyHead).Hash
[IO.File]::WriteAllText((Join-Path $mirror 'README.md'), 'pending', $utf8)
Invoke-FixtureGit $mirror @('add','README.md')
$savedIndex = (Get-FileHash -LiteralPath (Join-Path $mirror '.git/index')).Hash
$drift = Invoke-WorkspaceAudit @remoteParams -CheckRemotes -Fetch -Strict
$details = $drift.repositories[0].git.remoteCheck
$counts = $drift.summary.remoteChecks
Assert-Audit ($drift.summary.fetched -eq 1 -and $drift.summary.behind -eq 0 -and $drift.exitCode -eq 1) 'tracked-only fetch does not hide other drift'
Assert-Audit ($counts.changed -eq 1 -and $counts.stale -eq 1 -and $details.status -eq 'warning') 'strict ref drift'
Assert-Audit ($details.remotes[0].changed[0] -ceq 'unrequested-branch' -and $details.remotes[0].stale[0] -ceq 'gone') 'diagnostic branch names'
Assert-Audit (($details.branches | Where-Object name -eq 'old').status -eq 'gone') 'deleted upstream reported even if cached'
Assert-Audit (($details.branches | Where-Object name -eq 'side').behind -eq 1 -and $counts.behind -eq 1) 'non-current local branch compared to live tip'
Assert-Audit ((git -C $mirror rev-parse team/unrequested-branch) -eq $headBefore -and (git -C $mirror rev-parse team/gone) -eq $headBefore) 'no implicit refresh or prune'
Assert-Audit ((Get-FileHash -LiteralPath $readOnlyHead).Hash -eq $originalHead -and (Get-FileHash -LiteralPath (Join-Path $mirror '.git/index')).Hash -eq $savedIndex) 'preserve FETCH_HEAD and index'

Invoke-FixtureGit $mirror @('remote','add','backup',(Join-Path $sandbox 'DO_NOT_ECHO_REMOTE.bundle'))
$planned = Invoke-WorkspaceAudit @remoteParams -CheckRemotes -DryRun
Assert-Audit ($planned.summary.remoteChecks.planned -eq 2 -and $planned.summary.remoteChecks.checked -eq 0 -and $planned.summary.remoteChecks.failed -eq 0) 'dry run never calls missing transport'
$partial = Invoke-WorkspaceAudit @remoteParams -CheckRemotes
$backup = $partial.repositories[0].git.remoteCheck.remotes | Where-Object name -eq 'backup'
Assert-Audit ($partial.exitCode -eq 1 -and $partial.summary.remoteChecks.checked -eq 1 -and $partial.summary.remoteChecks.failed -eq 1) 'unreachable secondary remote cannot pass or mask other checks'
Assert-Audit ($backup.status -eq 'failed' -and $null -eq $backup.serverBranches -and $backup.reason) 'failure is not an empty remote'
Assert-Audit (($partial | ConvertTo-Json -Depth 9) -notmatch 'DO_NOT_ECHO|\.bundle') 'remote failure is redacted'
Invoke-FixtureGit $mirror @('remote','set-url','backup',$newBundle)
Invoke-FixtureGit $mirror @('config','remote.backup.fetch','+refs/heads/main:refs/remotes/backup/main')
$narrow = Invoke-WorkspaceAudit @remoteParams -CheckRemotes
$r = $narrow.repositories[0].git.remoteCheck.remotes | Where-Object name -eq 'team'
Assert-Audit ($r.duplicateOf -ceq 'backup' -and $narrow.summary.remoteChecks.duplicates -eq 1) 'duplicate effective fetch URLs'
$r = $narrow.repositories[0].git.remoteCheck.remotes | Where-Object name -eq 'backup'
Assert-Audit ($r.excluded -eq 1 -and $r.missing.Count -eq 1 -and $r.missing[0] -ceq 'main') 'single branch refspec limits missing refs'
Invoke-FixtureGit $mirror @('config','--add','remote.team.fetch','^refs/heads/unrequested-*')
$excluded = Invoke-WorkspaceAudit @remoteParams -CheckRemotes
Assert-Audit ($excluded.summary.remoteChecks.changed -eq 0 -and $excluded.summary.remoteChecks.excluded -eq 2) 'negative refspec excludes intentionally untracked branches'
Invoke-FixtureGit $mirror @('config','remote.backup.fetch','+refs/heads/*:refs/heads/*')
$unsupported = Invoke-WorkspaceAudit @remoteParams -CheckRemotes
$r = $unsupported.repositories[0].git.remoteCheck.remotes | Where-Object name -eq 'backup'
Assert-Audit ($r.reason -eq 'mapping' -and $r.status -eq 'warning' -and $r.missing.Count -eq 0) 'unsupported mappings cannot manufacture missing references'
$remoteJson = (& $entry -Root $mirror -CheckRemotes -Json) | ConvertFrom-Json
Assert-Audit ($remoteJson.remoteChecksRequested -and $remoteJson.repositories[0].git.remoteCheck.remotes[1].stale[0] -ceq 'gone') 'remote diagnostics survive JSON serialization'
$remoteHuman = (& $entry -Root $mirror -CheckRemotes -Language en) -join "`n"
Assert-Audit ($remoteHuman.Contains('backup') -and $remoteHuman.Contains('gone') -and $remoteHuman -notmatch 'DO_NOT_ECHO|audit\.') 'localized and redacted console findings'
$remoteRu = (& $entry -Root $mirror -CheckRemotes -DryRun -Language ru) -join "`n"
Assert-Audit ($remoteRu.Contains('team') -and $remoteRu -notmatch 'DO_NOT_ECHO|audit\.') 'translated remote preview'
Assert-Audit ((Get-AuditFetchError 'fatal: The requested URL returned error: 301') -eq 'redirect') 'redirect categorized without leaking a URL'
Assert-Audit ((Get-AuditFetchError "fatal: transport 'git' not allowed") -eq 'protocol') 'disabled protocol classified'
Assert-Audit ((Get-AuditFetchError 'Could not resolve host: redirect.invalid') -eq 'network') 'URL text must not trigger a redirect diagnosis'

# The live upstream can change before its objects have been downloaded.
$cold = New-FixtureDirectory (Join-Path $sandbox 'cold')
Invoke-FixtureGit $cold @('init','-q','-b','main')
Invoke-FixtureGit $cold @('remote','add','origin',$firstBundle)
Invoke-FixtureGit $cold @('fetch','-q','--no-tags','origin')
Invoke-FixtureGit $cold @('checkout','-q','-b','trunk','--track','origin/main')
Invoke-FixtureGit $cold @('remote','set-url','origin',$newBundle)
$coldParams = @{ Root=$cold; UserHome=$profileDir; ToolsFile=$remoteList; CheckRemotes=$true }
$unknown = Invoke-WorkspaceAudit @coldParams
$state = $unknown.repositories[0].git
Assert-Audit ($state.remoteCheck.branches[0].status -eq 'unknown' -and $null -eq $state.behind -and $null -eq $state.ahead) 'never report stale zero counts for an unknown tip'
Assert-Audit ($unknown.summary.remoteChecks.unknown -eq 1 -and $unknown.summary.remoteChecks.changed -eq 1) 'changed upstream without local object'
Assert-Audit ((git -C $cold rev-parse origin/main) -eq $headBefore) 'live comparison does not fetch'
Invoke-FixtureGit $cold @('commit','--allow-empty','-qm','divergence')
Invoke-FixtureGit $cold @('branch','private')
Invoke-FixtureGit $cold @('branch','--track','linked','trunk')
$both = Invoke-WorkspaceAudit @coldParams -Fetch
$states = $both.repositories[0].git.remoteCheck.branches
Assert-Audit (($states | Where-Object name -eq 'trunk').status -eq 'diverged' -and $both.summary.remoteChecks.ahead -eq 1 -and $both.summary.remoteChecks.behind -eq 1) 'divergence and counts on both sides'
Assert-Audit (($states | Where-Object name -eq 'private').status -eq 'untracked' -and ($states | Where-Object name -eq 'linked').status -eq 'localOnly') 'unpublished and local-only are distinct'
Invoke-FixtureGit $cold @('remote','set-url','origin',$firstBundle)
$older = Invoke-WorkspaceAudit @coldParams
Assert-Audit ($older.summary.ahead -eq 1 -and $older.summary.behind -eq 0 -and $older.repositories[0].git.ahead -eq 1) 'compare current branch against the advertised commit, not the cached ref'
Invoke-FixtureGit $cold @('remote','set-url','origin',(Join-Path $sandbox 'DO_NOT_ECHO_MISSING.bundle'))
$offlineCheck = Invoke-WorkspaceAudit @coldParams
Assert-Audit ($offlineCheck.exitCode -eq 1 -and $null -eq $offlineCheck.repositories[0].git.ahead -and $offlineCheck.summary.remoteChecks.stale -eq 0) 'unreachable upstream cannot keep cached counts or invent lost refs'
Invoke-FixtureGit $cold @('remote','set-url','origin','ssh://user@example.invalid/repo')
Invoke-FixtureGit $cold @('config','core.sshCommand','unsupported-client')
$unsupportedSsh = Invoke-WorkspaceAudit @coldParams
Assert-Audit ($unsupportedSsh.repositories[0].git.remoteCheck.remotes[0].reason -eq 'sshClient') 'reject unsupported SSH before launching transport'

# Fixtures for names and symbolic HEADs which Git bundles cannot preserve.
$sha256 = 'a' * 64
$ad = ConvertFrom-AuditAdvertisement ("ref: refs/heads/Main`tHEAD`n$sha256`tHEAD`n$sha256`trefs/heads/Main`n" +
    "$headBefore`trefs/heads/main`n$headBefore`trefs/heads/Keys`n$headBefore`trefs/remotes/team/HEAD`n")
Assert-Audit ($ad.defaultBranch -ceq 'Main' -and $ad.heads.psbase.Count -eq 3 -and $ad.heads['Main'] -ceq $sha256 -and $ad.heads['main'] -ceq $headBefore) 'symbolic HEAD, SHA-256, dictionary names and exact case'
Assert-Audit (-not (ConvertFrom-AuditAdvertisement "PRIVATE`trefs/heads/main")) 'malformed responses are not empty repositories'
Assert-Audit (-not (ConvertFrom-AuditAdvertisement "$headBefore`trefs/heads/main`n$headBefore`trefs/heads/main")) 'duplicate server refs rejected'
Assert-Audit ((ConvertFrom-AuditAdvertisement '').heads.psbase.Count -eq 0) 'successful empty repository'
$tracking = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$tracking['refs/remotes/team/HEAD'] = @{ target='refs/remotes/team/main'; oid=$headBefore }
$tracking['refs/remotes/team/main'] = @{ target=''; oid=$headBefore }
$sample = [pscustomobject]@{ name='team'; matched=0; serverBranches=0; excluded=0; defaultBranch=$null; headMismatch=$false; changed=@(); missing=@(); stale=@() }
Compare-AuditRemoteBranch $sample $ad $tracking (Get-AuditBranchFilter team '+refs/heads/*:refs/remotes/team/*')
Assert-Audit ($sample.headMismatch -and $sample.matched -eq 1 -and $sample.missing.Count -eq 2 -and $sample.stale.Count -eq 0) 'default branch drift and missing refs use exact case'
Invoke-FixtureGit $mirror @('symbolic-ref','refs/remotes/team/HEAD','refs/remotes/team/removed')
$gitProgram = (Get-Command git -CommandType Application | Select-Object -First 1).Source
$dangling = Get-AuditTrackingHead $gitProgram $mirror 'team'
Assert-Audit ($dangling -ceq 'refs/remotes/team/removed') 'read dangling remote HEAD even if for-each-ref omitted it'
Assert-Audit (-not (Get-AuditTrackingHead $gitProgram $mirror 'backup')) 'no cached default branch is allowed'
