# Optional read-only comparison. Keep transport data (including URLs) out of
# the objects returned to the caller. Git ref names are case-sensitive.
function ConvertFrom-AuditAdvertisement {
    param([string]$Text)
    $heads = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $default = $null
    foreach ($line in $Text -split '\r?\n') {
        if (-not $line) { continue }
        if ($line -cmatch '^ref: refs/heads/(\S+)\tHEAD$') {
            $default = $Matches[1]
        } elseif ($line -cmatch '^([0-9a-f]{40}|[0-9a-f]{64})\trefs/heads/(\S+)$') {
            if ($heads.ContainsKey($Matches[2])) { return }
            $heads[$Matches[2]] = $Matches[1]
        } elseif ($line -cnotmatch '^(?:[0-9a-f]{40}|[0-9a-f]{64}|ref: \S+)\t(?:HEAD|refs/(?!heads/)\S+)$') {
            # ls-remote's HEAD pattern also matches refs/remotes/.../HEAD.
            # Fail closed on malformed output instead of inventing stale refs.
            return
        }
    }
    [pscustomobject]@{ defaultBranch=$default; heads=$heads }
}

function Get-AuditBranchFilter {
    param([string]$Remote, [string]$Refspecs)
    # Compare only mappings that preserve the branch name. A deliberately
    # limited clone should not be told to fetch thousands of unrelated refs.
    $include = @()
    $exclude = @()
    $pattern = '^\+?refs/heads/(.+):refs/remotes/' + [regex]::Escape($Remote) + '/(.+)$'
    foreach ($line in $Refspecs -split '\r?\n') {
        if (-not $line) { continue }
        if ($line -cmatch '^\^refs/heads/(.+)$') {
            $exclude += [regex]::Escape($Matches[1]).Replace('\*','.*')
        } elseif ($line -cmatch $pattern -and $Matches[1] -ceq $Matches[2]) {
            $include += [regex]::Escape($Matches[1]).Replace('\*','.*')
        } elseif ($line -cnotmatch '^\+?refs/tags/[^:]+:refs/tags/') {
            return
        }
    }
    if (-not $include.Count) { return }
    $positive = '^(?:' + ($include -join '|') + ')$'
    if ($exclude.Count) { $positive = '^(?!(?:' + ($exclude -join '|') + ')$)' + $positive }
    return [regex]::new($positive)
}

function Get-AuditTrackingHead {
    param([string]$Git, [string]$Path, [string]$Remote)
    # for-each-ref omits symbolic refs whose target was already pruned.
    $head = Invoke-AuditProcess $Git @('-C',$Path,'symbolic-ref','--quiet','--no-recurse',"refs/remotes/$Remote/HEAD")
    if ($head.code -eq 0) { return $head.output.TrimEnd() }
    if ($head.code -ne 1) { throw 'unreadableTrackingHead' }
}

function Compare-AuditRemoteBranch {
    param($Result, $Advertisement, $Tracking, $Filter)
    $heads = $Advertisement.heads
    $Result.defaultBranch = $Advertisement.defaultBranch
    $Result.serverBranches = $heads.psbase.Count
    $prefix = "refs/remotes/$($Result.name)/"
    $head = $Tracking[$prefix + 'HEAD']
    if ($head -and $Result.defaultBranch) {
        $Result.headMismatch = $head.target -cne ($prefix + $Result.defaultBranch)
    }
    if (-not $Filter) { $Result.reason = 'mapping'; return }
    $changed = [Collections.Generic.List[string]]::new()
    $missing = [Collections.Generic.List[string]]::new()
    foreach ($name in $heads.psbase.Keys) {
        if (-not $Filter.IsMatch($name)) { $Result.excluded++; continue }
        $ref = $Tracking[$prefix + $name]
        if (-not $ref) { $missing.Add($name) }
        elseif ($ref.target -or $ref.oid -cne $heads[$name]) { $changed.Add($name) }
        else { $Result.matched++ }
    }
    $Result.changed = @($changed | Sort-Object -CaseSensitive)
    $Result.missing = @($missing | Sort-Object -CaseSensitive)
    $stale = foreach ($refName in $Tracking.psbase.Keys) {
        if (-not $refName.StartsWith($prefix, [StringComparison]::Ordinal)) { continue }
        $name = $refName.Substring($prefix.Length)
        if ($name -cne 'HEAD' -and $Filter.IsMatch($name) -and -not $heads.ContainsKey($name)) { $name }
    }
    $Result.stale = @($stale | Sort-Object -CaseSensitive)
}

function Invoke-AuditRemoteCheck {
    param([string]$Git, [string]$Path, [string]$Remote, $Context, [switch]$DryRun)
    $result = [pscustomobject]@{
        name=$Remote; status='failed'; reason=$null; duplicateOf=$null; pushDiffers=$null
        fetchUrls=0; pushUrls=0; defaultBranch=$null; headMismatch=$false
        serverBranches=$null; matched=0; excluded=0; missing=@(); changed=@(); stale=@()
    }
    if ($Remote -notmatch '^[a-z0-9_][a-z0-9_.-]*$') {
        $result.name = '?'
        $result.reason = 'remoteName'
        return $result
    }
    $base = @('-C',$Path)
    $connection = Get-AuditConnection $Git $Path $Remote
    if ($connection.reason) { $result.reason = $connection.reason; return $result }
    $result.fetchUrls = $connection.count
    if ($Context.urls.ContainsKey($connection.url)) { $result.duplicateOf = $Context.urls[$connection.url] }
    else { $Context.urls[$connection.url] = $Remote }
    $push = Invoke-AuditProcess $Git ($base + @('remote','get-url','--push','--all',$Remote))
    if ($push.code -ne 0 -or -not $push.output.Trim()) { $result.reason = 'other'; return $result }
    $pushUrls = $push.output.TrimEnd([char[]]"`r`n") -split '\r?\n'
    $result.pushUrls = $pushUrls.Count
    $result.pushDiffers = $pushUrls.Count -gt 1 -or $pushUrls[0] -cne $connection.url
    if ($DryRun) { $result.status = 'planned'; return $result }

    # Git uses the first effective fetch URL. Push-only destinations are never contacted.
    $arguments = $base + @('-c','credential.interactive=false','-c','core.hooksPath=/dev/null',
        '-c','http.followRedirects=false','ls-remote','--symref','--',$Remote,'HEAD','refs/heads/*')
    $run = Invoke-AuditProcess $Git $arguments 60 -GitFetch -SshCommand $connection.ssh
    if ($run.timeout) { $result.status = 'timeout'; return $result }
    if ($run.code -ne 0) { $result.reason = $run.reason; return $result }
    $advertisement = ConvertFrom-AuditAdvertisement $run.output
    if (-not $advertisement) { $result.reason = 'other'; return $result }
    $Context.servers[$Remote] = $advertisement.heads
    foreach ($tip in $advertisement.heads.psbase.Values) { [void]$Context.tips.Add($tip) }
    $headRef = "refs/remotes/$Remote/HEAD"
    if ($advertisement.defaultBranch -and -not $Context.tracking.ContainsKey($headRef)) {
        try {
            $target = Get-AuditTrackingHead $Git $Path $Remote
            if ($target) { $Context.tracking[$headRef] = @{ target=$target } }
        } catch { $result.reason = 'other' }
    }
    $specs = Invoke-AuditProcess $Git ($base + @('config','--get-all',"remote.$Remote.fetch"))
    $filter = if ($specs.code -eq 0) { Get-AuditBranchFilter $Remote $specs.output }
    Compare-AuditRemoteBranch $result $advertisement $Context.tracking $filter
    $result.status = if ($result.reason -or $result.duplicateOf -or $result.fetchUrls -gt 1 -or $result.headMismatch -or
        $result.changed.Count -or $result.missing.Count -or $result.stale.Count) { 'warning' } else { 'ok' }
    return $result
}

function Get-AuditLocalBranch {
    param([string]$Git, [string]$Path, $Ref, $Context, [switch]$DryRun)
    $branch = [pscustomobject]@{
        name=$Ref.name; upstream=$Ref.upstream; status='unknown'; ahead=$null; behind=$null
    }
    if ($DryRun) { $branch.status = 'planned'; return $branch }
    $base = @('-C',$Path)
    if (-not $Ref.remote) {
        # An old local branch may already be included in a published branch.
        # Only accept ancestry through a tip confirmed by the current checks.
        $branch.status = 'untracked'
        if ($Context.tips.Contains($Ref.oid)) { $branch.status = 'contained' }
        elseif ($Context.tips.Count) {
            $merged = Invoke-AuditProcess $Git ($base + @('for-each-ref',"--contains=$($Ref.oid)",
                '--format=%(objectname)','refs/remotes'))
            if ($merged.code -eq 0 -and -not $merged.stderr) {
                foreach ($oid in $merged.output -split '\r?\n') {
                    if ($Context.tips.Contains($oid)) { $branch.status = 'contained'; break }
                }
            }
        }
        return $branch
    }
    if ($Ref.remote -eq '.') { $branch.status = 'localOnly'; return $branch }
    $heads = $Context.servers[$Ref.remote]
    if ($null -eq $heads -or $Ref.source -cnotmatch '^refs/heads/(.+)$') { return $branch }
    $oid = $heads[$Matches[1]]
    if (-not $oid) { $branch.status = 'gone'; return $branch }
    if ($oid -ceq $Ref.oid) {
        $branch.ahead = $branch.behind = 0
        $branch.status = 'synced'
        return $branch
    }
    # The server may advertise an object that has not been downloaded yet.
    # Never substitute a count against the old tracking tip in that case.
    $diff = Invoke-AuditProcess $Git ($base + @('rev-list','--left-right','--count',"$($Ref.oid)...$oid",'--'))
    if ($diff.code -eq 0 -and -not $diff.stderr -and $diff.output -match '^(\d+)\s+(\d+)\s*$') {
        $branch.ahead = [int]$Matches[1]
        $branch.behind = [int]$Matches[2]
        $branch.status = if ($branch.ahead -and $branch.behind) { 'diverged' }
            elseif ($branch.ahead) { 'ahead' } else { 'behind' }
    }
    return $branch
}

function Get-AuditRemoteCheck {
    param([string]$Git, [string]$Path, [switch]$DryRun)
    $result = [pscustomobject]@{ status='error'; remotes=@(); branches=@() }
    $base = @('-C',$Path)
    $names = Invoke-AuditProcess $Git ($base + @('remote'))
    $format = '--format=%(refname)%09%(objectname)%09%(symref)%09%(upstream)%09%(upstream:remotename)%09%(upstream:remoteref)'
    $refs = Invoke-AuditProcess $Git ($base + @('for-each-ref',$format,'refs/heads','refs/remotes'))
    if ($names.code -ne 0 -or $names.stderr -or $refs.code -ne 0 -or $refs.stderr) { return $result }
    $context = @{
        urls=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        servers=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        tracking=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        tips=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    }
    $local = @(foreach ($line in $refs.output -split '\r?\n') {
        if (-not $line) { continue }
        $name, $oid, $target, $upstream, $remote, $source = $line -split '\t'
        if ($name -cmatch '^refs/heads/(.+)$') {
            [pscustomobject]@{ name=$Matches[1]; oid=$oid; upstream=$upstream; remote=$remote; source=$source }
        } else {
            $context.tracking[$name] = @{ oid=$oid; target=$target }
        }
    })
    $result.remotes = @(foreach ($remote in $names.output -split '\r?\n') {
        if ($remote) { Invoke-AuditRemoteCheck $Git $Path $remote $context -DryRun:$DryRun }
    })
    $result.branches = @(foreach ($ref in $local) {
        Get-AuditLocalBranch $Git $Path $ref $context -DryRun:$DryRun
    })
    $result.status = if (-not $result.remotes.Count) { 'none' }
        elseif ($result.remotes.status -contains 'failed' -or $result.remotes.status -contains 'timeout') { 'error' }
        elseif ($DryRun) { 'planned' }
        elseif ($result.remotes.status -contains 'warning' -or
                ($result.branches | Where-Object { $_.status -in @('gone','unknown','behind','diverged') })) { 'warning' }
        else { 'ok' }
    return $result
}

function Measure-AuditRemoteCheck {
    param($Repositories)
    $summary = [pscustomobject]@{
        total=0; checked=0; failed=0; planned=0; duplicates=0; separatePush=0; headMismatches=0
        serverBranches=0; matched=0; changed=0; missing=0; stale=0; excluded=0
        localBranches=0; ahead=0; behind=0; unknown=0; untracked=0; contained=0
    }
    foreach ($repo in $Repositories) {
        $check = $repo.git.remoteCheck
        foreach ($remote in $check.remotes) {
            $summary.total++
            if ($remote.status -eq 'planned') { $summary.planned++ }
            elseif ($remote.status -in @('failed','timeout')) { $summary.failed++ }
            else { $summary.checked++ }
            if ($remote.duplicateOf) { $summary.duplicates++ }
            if ($remote.pushDiffers) { $summary.separatePush++ }
            if ($remote.headMismatch) { $summary.headMismatches++ }
            $summary.serverBranches += [int]$remote.serverBranches
            $summary.matched += $remote.matched
            $summary.excluded += $remote.excluded
            $summary.changed += $remote.changed.Count
            $summary.missing += $remote.missing.Count
            $summary.stale += $remote.stale.Count
        }
        foreach ($branch in $check.branches) {
            $summary.localBranches++
            if ($branch.ahead -gt 0) { $summary.ahead++ }
            if ($branch.behind -gt 0) { $summary.behind++ }
            if ($branch.status -eq 'untracked') { $summary.untracked++ }
            if ($branch.status -eq 'contained') { $summary.contained++ }
            if ($branch.status -in @('unknown','gone')) { $summary.unknown++ }
        }
    }
    return $summary
}
