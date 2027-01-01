. (Join-Path $PSScriptRoot 'audit-tools.ps1')

. (Join-Path $PSScriptRoot 'audit-probes.ps1')

. (Join-Path $PSScriptRoot 'audit-remotes.ps1')

function Invoke-AuditProcess {
    param([string]$Executable, [string[]]$Arguments, [int]$TimeoutSeconds = 30, [switch]$GitFetch,
        [switch]$ToolProbe, [string]$SshCommand)

    $process = New-Object Diagnostics.Process
    $info = $process.StartInfo
    $info.FileName = $Executable
    $info.WorkingDirectory = $PSScriptRoot
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.RedirectStandardInput = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    if ($ToolProbe -and [IO.Path]::GetExtension($Executable) -eq '.cmd') {
        # Never pass free-form arguments or a tool list row to cmd.exe.
        $options = $Arguments -join ' '
        if ($options -notin @('--version','--help','docs-governance','release-pin --help') -or
            $Executable -match '["\r\n%]') { throw 'invalidProbe' }
        $info.FileName = Join-Path $env:SystemRoot 'System32/cmd.exe'
        $info.EnvironmentVariables['DWM_PROBE_CMD'] = $Executable
        $info.Arguments = '/d /v:off /s /c ""%DWM_PROBE_CMD%" ' + $options + '"'
    } elseif ($null -ne $info.ArgumentList) {
        foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    } else {
        # Windows PowerShell 5.1 has no ArgumentList. Inputs are fixed switches
        # and absolute Windows paths (no quotes). Escape trailing backslashes.
        $quoted = foreach ($arg in $Arguments) {
            if ($arg.Contains('"')) { throw 'invalidArgument' }
            '"' + ($arg -replace '(\\+)$', '$1$1') + '"'
        }
        $info.Arguments = $quoted -join ' '
    }

    # Keep a caller's GIT_DIR, trace flags, alternate index or config from
    # changing which checkout is inspected. Applies to Git invoked by ECC too.
    foreach ($key in @($info.EnvironmentVariables.Keys)) {
        if ($key -like 'GIT_*') { $info.EnvironmentVariables.Remove($key) }
    }
    $info.EnvironmentVariables['GIT_OPTIONAL_LOCKS'] = '0'
    $info.EnvironmentVariables['GIT_TERMINAL_PROMPT'] = '0'
    $info.EnvironmentVariables['GIT_NO_LAZY_FETCH'] = '1'
    $info.EnvironmentVariables['GIT_ALLOW_PROTOCOL'] = 'none'
    if ($ToolProbe) {
        $info.EnvironmentVariables.Remove('PYTHONPATH')
        $info.EnvironmentVariables.Remove('NODE_OPTIONS')
        $info.EnvironmentVariables['PYTHONDONTWRITEBYTECODE'] = '1'
        $info.EnvironmentVariables['PYTHONUTF8'] = '1'
        $info.EnvironmentVariables['NO_COLOR'] = '1'
    }
    if ($GitFetch) {
        $info.EnvironmentVariables['GIT_ALLOW_PROTOCOL'] = 'https:ssh:file'
        $info.EnvironmentVariables['GCM_INTERACTIVE'] = 'never'
        if ($SshCommand) { $info.EnvironmentVariables['GIT_SSH_COMMAND'] = $SshCommand }
        $info.EnvironmentVariables['LC_ALL'] = 'C'
    }
    $info.EnvironmentVariables['GIT_CONFIG_COUNT'] = '2'
    $info.EnvironmentVariables['GIT_CONFIG_KEY_0'] = 'core.fsmonitor'
    $info.EnvironmentVariables['GIT_CONFIG_VALUE_0'] = 'false'
    $info.EnvironmentVariables['GIT_CONFIG_KEY_1'] = 'core.untrackedCache'
    $info.EnvironmentVariables['GIT_CONFIG_VALUE_1'] = 'false'
    $result = [pscustomobject]@{ code=-1; output=''; stderr=$false; timeout=$false; reason=$null }
    try {
        [void]$process.Start()
        $process.StandardInput.Close()
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $result.timeout = $true
            if ($PSVersionTable.PSVersion.Major -ge 7) { $process.Kill($true) } else { $process.Kill() }
        } elseif ($outTask.Wait(2000) -and $errTask.Wait(2000)) {
            $result.code = $process.ExitCode
            $result.output = $outTask.Result
            $result.stderr = -not [string]::IsNullOrWhiteSpace($errTask.Result)
            if ($GitFetch -and $result.code -ne 0) { $result.reason = Get-AuditFetchError $errTask.Result }
        }
    } catch {
        # No raw process errors, paths from Git output or tracebacks in reports.
        $result.code = -1
    } finally { $process.Dispose() }
    return $result
}

function Get-AuditFetchError {
    param([string]$Message)
    switch -Regex ($Message) {
        'unable to update url base from redirection|redirecting to |returned error: 30[12378]\b' { return 'redirect' }
        'transport .* not allowed' { return 'protocol' }
        'identity file .*not accessible|identity file .*no such file|no such identity' { return 'identity' }
        'host key verification failed|host identification has changed|no .*host key is known' { return 'hostKey' }
        'cannot prompt|could not read (username|password)|authentication failed|permission denied|unable to get password|terminal prompts disabled|error: (401|403)' { return 'authentication' }
        'could not resolve|connection (refused|timed out|reset)|failed to connect|network is unreachable' { return 'network' }
        'couldn.t find remote ref' { return 'branchMissing' }
        'repository .*not found|repository not found|does not appear to be a git repository' { return 'repository' }
        default { return 'other' }
    }
}

function Get-AuditSshCommand {
    param([string]$Configured)
    if (-not $Configured) { $Configured = 'ssh' }
    # Keep a trusted repository's OpenSSH executable and options. Put the
    # non-interactive options first because OpenSSH uses the first value.
    if ($Configured -match '[;&|<>$`\r\n]' -or
        $Configured -notmatch '^((?:"[^"]*[\\/]ssh(?:\.exe)?"|''[^'']*[\\/]ssh(?:\.exe)?''|(?:[^\s"'' ]*[\\/])?ssh(?:\.exe)?))([ \t].*)?$') {
        return
    }
    return $Matches[1] + ' -o BatchMode=yes -o StrictHostKeyChecking=yes -o UpdateHostKeys=no -o ConnectTimeout=10' + $Matches[2]
}

function Get-AuditConnection {
    param([string]$Git, [string]$Path, [string]$Remote)
    # Internal only. Never serialize the URL or SSH options in a report.
    $connection = [pscustomobject]@{ url=$null; count=0; ssh=$null; reason='other' }
    $base = @('-C',$Path)
    $url = Invoke-AuditProcess $Git ($base + @('remote','get-url','--all',$Remote))
    if ($url.code -ne 0 -or -not $url.output.Trim()) { return $connection }
    $urls = $url.output.TrimEnd([char[]]"`r`n") -split '\r?\n'
    $connection.url = $urls[0]
    $connection.count = $urls.Count
    if ($connection.url -match '^(?:ssh://|(?:[^/\s:]+@)?[^/\s:]+:(?![\\/]))') {
        $config = Invoke-AuditProcess $Git ($base + @('config','--get','core.sshCommand'))
        if ($config.code -notin @(0,1)) { return $connection }
        $connection.ssh = Get-AuditSshCommand $config.output.Trim()
        if (-not $connection.ssh) { $connection.reason = 'sshClient'; return $connection }
    }
    $connection.reason = $null
    return $connection
}

function Invoke-AuditFetch {
    param([string]$Git, [string]$Path, [switch]$DryRun, [ref]$FailureReason)
    $base = @('-C',$Path)
    # Resolve the current branch's actual mapping, including non-origin remotes.
    # Never use a configured wildcard refspec to choose what can be written.
    $format = '--format=%(HEAD)%09%(upstream:remotename)%09%(upstream:remoteref)%09%(upstream)'
    $refs = Invoke-AuditProcess $Git ($base + @('for-each-ref',$format,'refs/heads'))
    if ($refs.timeout) { return 'timeout' }
    if ($refs.code -ne 0 -or $refs.stderr) { return 'failed' }
    if ($refs.output -notmatch '(?m)^\*\t([^\t\r\n]*)\t([^\t\r\n]*)\t([^\t\r\n]*)\r?$') { return 'noUpstream' }
    $remote, $source, $target = $Matches[1], $Matches[2], $Matches[3]
    if (-not $remote) { return 'noUpstream' }
    if ($remote -eq '.') { return 'localOnly' }
    if ($remote -notmatch '^[a-z0-9_][a-z0-9_.-]*$' -or
        $source -cnotmatch '^refs/heads/[^":]+$' -or $target -match '[" :]' -or
        -not $target.StartsWith("refs/remotes/$remote/", [StringComparison]::Ordinal) -or
        $target.EndsWith('/HEAD')) { return 'invalidTracking' }
    # A symbolic remote-tracking ref could redirect a write into refs/heads.
    $sym = Invoke-AuditProcess $Git ($base + @('symbolic-ref','--quiet',$target))
    if ($sym.code -ne 1) { return 'invalidTracking' }
    if ($DryRun) { return 'planned' }
    $connection = Get-AuditConnection $Git $Path $remote
    if ($connection.reason) { $FailureReason.Value = $connection.reason; return 'failed' }
    $argsList = $base + @('-c','credential.interactive=false','-c','core.hooksPath=/dev/null',
        'fetch','--quiet','--atomic','--no-tags','--no-prune','--no-prune-tags',
        '--no-write-fetch-head','--no-recurse-submodules','--no-auto-maintenance',
        '--no-write-commit-graph','--refmap=','--',$remote,"${source}:$target")
    $run = Invoke-AuditProcess $Git $argsList 60 -GitFetch -SshCommand $connection.ssh
    if ($run.timeout) { return 'timeout' }
    if ($run.code -ne 0) { $FailureReason.Value = $run.reason; return 'failed' }
    return 'fetched'
}

function ConvertFrom-AuditGitStatus {
    param([string]$Text)
    if ($Text -notmatch '(?m)^# branch\.head ([^\r\n]+)\r?$') {
        return [pscustomobject]@{ status='invalid'; dirty=$null }
    }
    $git = [pscustomobject]@{
        status='ok'; branch=$Matches[1]; dirty=($Text -match '(?m)^[12u?] ')
        conflicts=[regex]::Matches($Text, '(?m)^u ').Count
        upstream=($Text -match '(?m)^# branch\.upstream '); ahead=$null; behind=$null
    }
    if ($Text -match '(?m)^# branch\.ab \+(\d+) -(\d+)\r?$') {
        $git.ahead = [int]$Matches[1]
        $git.behind = [int]$Matches[2]
    }
    return $git
}

function Get-AuditGitStatus {
    param([string]$Path, [string]$Git, [switch]$Fetch, [switch]$DryRun)
    if (-not $Git) { return [pscustomobject]@{ status='unavailable'; dirty=$null } }
    $base = @('-C', $Path)
    # Guard against Git walking past a broken .git marker to an ancestor.
    $probe = Invoke-AuditProcess $Git ($base + @('rev-parse','--show-prefix','--is-inside-work-tree'))
    if ($probe.timeout) { return [pscustomobject]@{ status='timeout'; dirty=$null } }
    if ($probe.code -ne 0 -or $probe.output -notmatch '^\r?\ntrue\r?\n$') {
        return [pscustomobject]@{ status='invalid'; dirty=$null }
    }
    # status can execute external clean filters even without a checkout.
    $files = Invoke-AuditProcess $Git ($base + @('ls-files','--',':(exclude,attr:!filter)'))
    if ($files.timeout) { return [pscustomobject]@{ status='timeout'; dirty=$null } }
    if ($files.code -ne 0 -or $files.stderr) { return [pscustomobject]@{ status='error'; dirty=$null } }
    if ($files.output) { return [pscustomobject]@{ status='filtered'; dirty=$null } }
    $reason = $null
    $fetchState = if ($Fetch) { Invoke-AuditFetch $Git $Path -DryRun:$DryRun -FailureReason ([ref]$reason) } else { 'notRequested' }
    $state = Invoke-AuditProcess $Git ($base + @('status','--porcelain=v2','--branch','--no-renames',
        '--ignore-submodules=all','--untracked-files=normal'))
    if ($state.timeout) { return [pscustomobject]@{ status='timeout'; dirty=$null; fetch=$fetchState } }
    if ($state.code -ne 0 -or $state.stderr) { return [pscustomobject]@{ status='error'; dirty=$null; fetch=$fetchState } }
    $result = ConvertFrom-AuditGitStatus $state.output
    if ($result.status -eq 'ok' -and $fetchState -in @('failed','timeout','invalidTracking')) {
        $result.ahead = $result.behind = $null
    }
    $result | Add-Member -NotePropertyName fetch -NotePropertyValue $fetchState
    if ($reason) { $result | Add-Member -NotePropertyName fetchReason -NotePropertyValue $reason }
    return $result
}

function ConvertFrom-AuditDocsResult {
    param([int]$Code, [string]$Text)
    $warnings = $errors = 0
    $section = 'other'
    $findings = [ordered]@{}
    foreach ($line in $Text -split '\r?\n') {
        if ($line -cmatch '^\[(spine|context|adr|artifacts|modules)\]$') { $section = $Matches[1] }
        elseif ($line.StartsWith('[')) { $section = 'other' }
        if ($line -cnotmatch '^  (WARN:|✗) ') { continue }
        if (-not $findings.Contains($section)) {
            $findings[$section] = [pscustomobject]@{ section=$section; warnings=0; errors=0 }
        }
        if ($Matches[1] -eq 'WARN:') {
            $warnings++
            $findings[$section].warnings++
        } else {
            $errors++
            $findings[$section].errors++
        }
    }
    $status = 'error'
    if ($Code -eq 0 -and $errors -eq 0 -and $Text.TrimEnd() -match '(?m)^✓ Deterministic audit passed\.[^\r\n]*\z') {
        $status = if ($warnings) { 'warning' } else { 'passed' }
    } elseif ($Code -eq 1 -and $errors -gt 0 -and
        $Text.TrimEnd() -match '(?m)^✗ Deterministic audit failed with (\d+) issue\(s\)\.[^\r\n]*\z' -and [int]$Matches[1] -eq $errors) {
        $status = 'failed'
    }
    [pscustomobject]@{ status=$status; warnings=$warnings; errors=$errors; findings=@($findings.Values) }
}

function Get-AuditDocsStatus {
    param([string]$Path, $Inventory, [string]$GitStatus, [switch]$Docs)
    if (-not $Docs) { return [pscustomobject]@{ status='notRequested' } }
    if (-not $Inventory.Python -or -not $Inventory.Ecc -or $GitStatus -notin @('ok','filtered')) {
        return [pscustomobject]@{ status='skipped' }
    }
    # Only the installed skill, never a script found by searching the workspace.
    # Ignore PYTHONPATH and site customizations, retain ECC's sibling imports.
    $run = Invoke-AuditProcess $Inventory.Python @('-E','-S','-B','-X','utf8',$Inventory.Ecc,
        '--root',$Path,'--scope','full') 120
    if ($run.timeout) { return [pscustomobject]@{ status='timeout' } }
    if ($run.stderr) { return [pscustomobject]@{ status='error' } }
    return ConvertFrom-AuditDocsResult $run.code $run.output
}

function Get-AuditRepository {
    param([IO.DirectoryInfo]$Directory, $Inventory, [switch]$Docs, [switch]$Fetch, [switch]$DryRun, [switch]$CheckRemotes)
    $path = $Directory.FullName
    $readme = $null
    try {
        $marker = Get-Item -LiteralPath (Join-Path $path '.git') -Force -ErrorAction Stop
        if ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $git = [pscustomobject]@{ status='invalid'; dirty=$null }
        } else {
            $git = Get-AuditGitStatus $path $Inventory.Git -Fetch:$Fetch -DryRun:$DryRun
        }
        $readme = [bool](Get-ChildItem -LiteralPath $path -File -Force -Filter 'README*' -ErrorAction Stop |
            Where-Object { $_.Name -match '^README(\..+)?$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
            Select-Object -First 1)
    } catch { $git = [pscustomobject]@{ status='error'; dirty=$null } }
    if (-not $git.fetch) {
        $git | Add-Member -NotePropertyName fetch -NotePropertyValue $(if ($Fetch) { 'skipped' } else { 'notRequested' })
    }
    if ($CheckRemotes) {
        $check = [pscustomobject]@{ status='skipped'; remotes=@(); branches=@() }
        if ($git.status -eq 'ok') {
            try {
                $check = Get-AuditRemoteCheck $Inventory.Git $path -DryRun:$DryRun
            } catch {
                $check.status = 'error'
            }
            if ($git.upstream -and -not $DryRun -and $git.fetch -notin @('failed','timeout','invalidTracking')) {
                $current = $check.branches | Where-Object { $_.name -ceq $git.branch }
                if ($current.status -ne 'localOnly') {
                    $git.ahead = $current.ahead
                    $git.behind = $current.behind
                }
            }
        }
        $git | Add-Member -NotePropertyName remoteCheck -NotePropertyValue $check
    }
    $documentation = Get-AuditDocsStatus $path $Inventory $git.status -Docs:$Docs
    $status = 'ok'
    if ($git.status -eq 'filtered' -or $git.behind -gt 0 -or $documentation.status -eq 'warning' -or
        $git.fetch -in @('noUpstream','localOnly','skipped') -or $git.remoteCheck.status -in @('warning','none','skipped')) {
        $status = 'warning'
    }
    if ($git.status -notin @('ok','filtered') -or $git.conflicts -gt 0 -or $git.fetch -in @('failed','timeout','invalidTracking') -or
        $git.remoteCheck.status -eq 'error' -or $documentation.status -in @('failed','error','timeout','skipped')) {
        $status = 'error'
    }
    [pscustomobject]@{ name=$Directory.Name; status=$status; readme=$readme; git=$git; docs=$documentation }
}

function Invoke-WorkspaceAudit {
    param(
        [string]$Root,
        [string]$ToolsFile,
        [string]$UserHome = $HOME,
        [scriptblock]$OnRepository,
        [switch]$Docs,
        [switch]$Fetch,
        [switch]$CheckRemotes,
        [switch]$CheckTools,
        [switch]$DryRun,
        [switch]$Strict
    )
    $summary = [pscustomobject]@{
        repositories=0; dirty=0; ahead=0; behind=0; conflicts=0; tools=0; available=0
        fetched=0; fetchSkipped=0; fetchFailed=0
        probesPassed=0; probesFailed=0; probesSkipped=0; versions=0
        docsChecked=0; docsWarnings=0; docsErrors=0; warnings=0; errors=0
    }
    $versionFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'VERSION'
    $report = [pscustomobject]@{
        schemaVersion=1; toolVersion=[IO.File]::ReadAllText($versionFile).Trim()
        startedAtUtc=[DateTime]::UtcNow.ToString('o')
        root=$null; docsRequested=[bool]$Docs; strict=[bool]$Strict
        fetchRequested=[bool]$Fetch; toolChecksRequested=[bool]$CheckTools; dryRun=[bool]$DryRun
        remoteChecksRequested=[bool]$CheckRemotes
        tools=@(); repositories=@(); skippedDirectories=@()
        problem=$null; summary=$summary; exitCode=2
    }
    try {
        $dir = Get-Item -LiteralPath $Root -Force -ErrorAction Stop
        if ($dir -isnot [IO.DirectoryInfo] -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'invalidRoot' }
        $report.root = $dir.FullName
        $single = Test-Path -LiteralPath (Join-Path $dir.FullName '.git') -ErrorAction Stop
        $candidates = if ($single) { $dir } else {
            Get-ChildItem -LiteralPath $dir.FullName -Directory -Force -ErrorAction Stop | Sort-Object Name
        }
    } catch {
        $report.problem = 'invalidRoot'
        return $report
    }
    try {
        $inventory = Read-AuditTools $ToolsFile $UserHome -Docs:$Docs -CheckTools:$CheckTools
    } catch {
        $report.problem = 'invalidTools'
        return $report
    }
    $report.tools = $inventory.Tools
    $summary.tools = $report.tools.Count
    foreach ($tool in $report.tools) {
        if ($tool.status -eq 'ok') { $summary.available++ }
        $issue = $tool.status -ne 'ok'
        if ($CheckTools) {
            $check = Invoke-AuditToolCheck $tool $inventory -DryRun:$DryRun
            $tool | Add-Member -NotePropertyName check -NotePropertyValue $check
            if ($check.version) { $summary.versions++ }
            if ($check.status -eq 'passed') { $summary.probesPassed++ }
            elseif ($check.status -in @('skipped','planned','unsupported')) { $summary.probesSkipped++ }
            else { $summary.probesFailed++ }
            if ($check.status -notin @('passed','planned')) { $issue = $true }
        }
        if ($issue) {
            if ($tool.required) { $summary.errors++ } else { $summary.warnings++ }
        }
    }
    $report.repositories = @(foreach ($candidate in $candidates) {
        if ($candidate.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $report.skippedDirectories += $candidate.Name
            continue
        }
        try {
            if (-not (Test-Path -LiteralPath (Join-Path $candidate.FullName '.git') -ErrorAction Stop)) { continue }
        } catch {
            $report.skippedDirectories += $candidate.Name
            $summary.errors++
            continue
        }
        if ($OnRepository) { $null = & $OnRepository $candidate.Name }
        Get-AuditRepository $candidate $inventory -Docs:$Docs -Fetch:$Fetch -DryRun:$DryRun -CheckRemotes:$CheckRemotes
    })
    $summary.repositories = $report.repositories.Count
    if ($CheckRemotes) {
        $summary | Add-Member -NotePropertyName remoteChecks -NotePropertyValue (Measure-AuditRemoteCheck $report.repositories)
    }
    if (-not $summary.repositories) {
        $report.problem = 'noRepositories'
        $summary.errors++
    }
    foreach ($repo in $report.repositories) {
        if ($repo.git.fetch -eq 'fetched') { $summary.fetched++ }
        elseif ($repo.git.fetch -in @('failed','timeout','invalidTracking')) { $summary.fetchFailed++ }
        elseif ($Fetch) { $summary.fetchSkipped++ }
        if ($repo.git.dirty) { $summary.dirty++ }
        if ($repo.git.ahead -gt 0) { $summary.ahead++ }
        if ($repo.git.behind -gt 0) { $summary.behind++ }
        if ($repo.git.conflicts -gt 0) { $summary.conflicts++ }
        if ($repo.docs.status -in @('passed','warning','failed')) { $summary.docsChecked++ }
        $summary.docsWarnings += [int]$repo.docs.warnings
        $summary.docsErrors += [int]$repo.docs.errors
        if ($repo.status -eq 'error') { $summary.errors++ }
        if ($repo.status -eq 'warning') { $summary.warnings++ }
    }
    $report.exitCode = [int]($summary.errors -gt 0 -or ($Strict -and $summary.warnings -gt 0))
    return $report
}
