. (Join-Path $PSScriptRoot 'audit-tools.ps1')

function Invoke-AuditProcess {
    param([string]$Executable, [string[]]$Arguments, [int]$TimeoutSeconds = 30)

    $process = New-Object Diagnostics.Process
    $info = $process.StartInfo
    $info.FileName = $Executable
    $info.WorkingDirectory = $PSScriptRoot
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    if ($null -ne $info.ArgumentList) {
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
    $info.EnvironmentVariables['GIT_CONFIG_COUNT'] = '2'
    $info.EnvironmentVariables['GIT_CONFIG_KEY_0'] = 'core.fsmonitor'
    $info.EnvironmentVariables['GIT_CONFIG_VALUE_0'] = 'false'
    $info.EnvironmentVariables['GIT_CONFIG_KEY_1'] = 'core.untrackedCache'
    $info.EnvironmentVariables['GIT_CONFIG_VALUE_1'] = 'false'
    $result = [pscustomobject]@{ code=-1; output=''; stderr=$false; timeout=$false }
    try {
        [void]$process.Start()
        $outTask = $process.StandardOutput.ReadToEndAsync()
        $errTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $result.timeout = $true
            if ($PSVersionTable.PSVersion.Major -ge 7) { $process.Kill($true) } else { $process.Kill() }
        } elseif ($outTask.Wait(2000) -and $errTask.Wait(2000)) {
            $result.code = $process.ExitCode
            $result.output = $outTask.Result
            $result.stderr = -not [string]::IsNullOrWhiteSpace($errTask.Result)
        }
    } catch {
        # No raw process errors, paths from Git output or tracebacks in reports.
        $result.code = -1
    } finally { $process.Dispose() }
    return $result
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
    param([string]$Path, [string]$Git)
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
    $state = Invoke-AuditProcess $Git ($base + @('status','--porcelain=v2','--branch','--no-renames',
        '--ignore-submodules=all','--untracked-files=normal'))
    if ($state.timeout) { return [pscustomobject]@{ status='timeout'; dirty=$null } }
    if ($state.code -ne 0 -or $state.stderr) { return [pscustomobject]@{ status='error'; dirty=$null } }
    return ConvertFrom-AuditGitStatus $state.output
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
    param([IO.DirectoryInfo]$Directory, $Inventory, [switch]$Docs)
    $path = $Directory.FullName
    $readme = $null
    try {
        $marker = Get-Item -LiteralPath (Join-Path $path '.git') -Force -ErrorAction Stop
        if ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $git = [pscustomobject]@{ status='invalid'; dirty=$null }
        } else {
            $git = Get-AuditGitStatus $path $Inventory.Git
        }
        $readme = [bool](Get-ChildItem -LiteralPath $path -File -Force -Filter 'README*' -ErrorAction Stop |
            Where-Object { $_.Name -match '^README(\..+)?$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
            Select-Object -First 1)
    } catch { $git = [pscustomobject]@{ status='error'; dirty=$null } }
    $documentation = Get-AuditDocsStatus $path $Inventory $git.status -Docs:$Docs
    $status = 'ok'
    if ($git.status -eq 'filtered' -or $git.behind -gt 0 -or $documentation.status -eq 'warning') {
        $status = 'warning'
    }
    if ($git.status -notin @('ok','filtered') -or $git.conflicts -gt 0 -or
        $documentation.status -in @('failed','error','timeout','skipped')) {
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
        [switch]$Strict
    )
    $summary = [pscustomobject]@{
        repositories=0; dirty=0; ahead=0; behind=0; conflicts=0; tools=0; available=0
        docsChecked=0; docsWarnings=0; docsErrors=0; warnings=0; errors=0
    }
    $versionFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'VERSION'
    $report = [pscustomobject]@{
        schemaVersion=1; toolVersion=[IO.File]::ReadAllText($versionFile).Trim()
        startedAtUtc=[DateTime]::UtcNow.ToString('o')
        root=$null; docsRequested=[bool]$Docs; strict=[bool]$Strict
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
        $inventory = Read-AuditTools $ToolsFile $UserHome -Docs:$Docs
    } catch {
        $report.problem = 'invalidTools'
        return $report
    }
    $report.tools = $inventory.Tools
    $summary.tools = $report.tools.Count
    foreach ($tool in $report.tools) {
        if ($tool.status -eq 'ok') { $summary.available++ }
        elseif ($tool.required) { $summary.errors++ }
        else { $summary.warnings++ }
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
        Get-AuditRepository $candidate $inventory -Docs:$Docs
    })
    $summary.repositories = $report.repositories.Count
    if (-not $summary.repositories) {
        $report.problem = 'noRepositories'
        $summary.errors++
    }
    foreach ($repo in $report.repositories) {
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
