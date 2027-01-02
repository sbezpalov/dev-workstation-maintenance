. (Join-Path $PSScriptRoot 'workspace-audit.ps1')
. (Join-Path $PSScriptRoot 'profile-inventory.ps1')

# Local data is never evaluated or passed to a package manager. Even an
# explicitly chosen directory must stay outside checkouts and linked paths.
function Get-ProfileFolder {
    param([string]$Directory)
    if (-not $Directory) {
        # A sandboxed process can have an ephemeral LocalApplicationData.
        # Use the same user-relative directory inside and outside that process.
        $relative = if ($env:OS -eq 'Windows_NT') { 'AppData/Local' } else { '.local/share' }
        $base = Join-Path $HOME $relative
        $Directory = Join-Path $base 'dev-workstation-maintenance'
    }
    if ($Directory -match '^[\\/]{2}' -or -not [IO.Path]::IsPathRooted($Directory)) { throw 'unsafePath' }
    $folder = [IO.DirectoryInfo]::new($Directory)
    if (-not $folder.Parent) { throw 'unsafePath' }
    for ($dir = $folder; $dir; $dir = $dir.Parent) {
        if ($dir.Name -eq '.git' -or [IO.File]::Exists($dir.FullName)) { throw 'unsafePath' }
        if (-not $dir.Exists) { continue }
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint -or
            (Test-Path -LiteralPath (Join-Path $dir.FullName '.git') -ErrorAction Stop)) { throw 'unsafePath' }
    }
    if ($folder.Exists) {
        foreach ($file in $folder.GetFileSystemInfos('developer-profile*.json*')) {
            if ($file.Attributes -band ([IO.FileAttributes]::Directory -bor [IO.FileAttributes]::ReparsePoint)) { throw 'unsafePath' }
        }
    }
    return $folder.FullName
}

function Read-ProfileJson {
    param([string]$File)
    if (([IO.FileInfo]$File).Length -gt 8MB) { throw 'oversized' }
    $text = [IO.File]::ReadAllText($File,[Text.UTF8Encoding]::new($false,$true))
    if ($text -match '^\s*\[\s*\]\s*$') { return }
    $data = $text | ConvertFrom-Json -ErrorAction Stop
    if ($null -eq $data) { throw 'invalidJson' }
    return $data
}

function Read-ProfileSourceConfig {
    param([string]$Directory, [string]$UserHome)
    $file = Join-Path $Directory 'developer-profile.sources.json'
    $sources = @{ roots=@{}; commands=@{}; refs=@{} }
    if (-not [IO.File]::Exists($file)) { return $sources }
    $doc = Read-ProfileJson $file
    if ($doc.developerProfileSources -ne 1 -or
        @($doc.PSObject.Properties.Name | Where-Object { $_ -notin 'developerProfileSources','roots','commands','refs' }).Count) { throw 'invalidSources' }
    foreach ($section in $sources.Keys) {
        if ($null -eq $doc.$section) { continue }
        if ($doc.$section -isnot [pscustomobject]) { throw 'invalidSources' }
        foreach ($prop in $doc.$section.PSObject.Properties) {
            $name = $prop.Name
            $value = $prop.Value
            if ($name -notmatch '^[a-z0-9][a-z0-9._-]{0,79}$' -or $value -isnot [string]) { throw 'invalidSources' }
            switch ($section) {
                'roots' {
                    if ($name -eq 'workspace' -or $value -notmatch '^[\p{L}\d_. -]+(?:/[\p{L}\d_. -]+)*$' -or
                        $value -match '[. ](?:/|$)|(^|/)\.git(/|$)') { throw 'invalidSources' }
                    $value = Join-Path $UserHome $value
                }
                'refs' {
                    if ($value -notmatch '^refs/(?:[a-z0-9_][a-z0-9_.-]*/)+$') { throw 'invalidSources' }
                }
                'commands' {
                    if ($value -notmatch '^(winget|npm|pip|repo|local|manual):@?[a-z0-9][a-z0-9._-]*(?:/[a-z0-9][a-z0-9._-]*)?$') { throw 'invalidSources' }
                }
            }
            $sources[$section][$name] = $value
        }
    }
    foreach ($label in $sources.refs.Keys) {
        if (-not $sources.roots.ContainsKey($label)) { throw 'invalidSources' }
    }
    return $sources
}

function Get-ProfileIndex {
    param($Entries)
    if ($Entries -isnot [array] -or $Entries.Count -eq 0) { throw 'empty' }
    $index = @{}
    foreach ($item in $Entries) {
        if ($item.type -notin 'command','script','repository','ref','skill','plugin','mcp','extension','npm','python','application') { throw 'invalidEntry' }
        foreach ($key in 'type','scope','name','version','source','branch') {
            if ($item.$key -isnot [string] -or $item.$key.Length -gt 512 -or $item.$key -match '[\p{Cc}\p{Cf}|]') { throw 'invalidEntry' }
        }
        if (-not $item.name -or -not $item.scope -or @($item.PSObject.Properties).Count -ne 6) { throw 'invalidEntry' }
        $id = "$($item.type)|$($item.scope)|$($item.name)"
        if ($index.ContainsKey($id)) { throw 'duplicateEntry' }
        $index[$id] = $item
    }
    return $index
}

function Read-DeveloperProfile {
    param([string]$File)
    $doc = Read-ProfileJson $File
    if ($doc.developerProfileVersion -ne 1 -or -not $doc.capturedAtUtc -or
        $doc.toolVersion -notmatch '^\d+\.\d+\.\d+$' -or @($doc.PSObject.Properties).Count -ne 4) { throw 'invalidProfile' }
    [void]([datetime]$doc.capturedAtUtc)
    [void](Get-ProfileIndex $doc.entries)
    return $doc
}

function Compare-ProfileInventory {
    param($Saved, $Current)
    $before = Get-ProfileIndex $Saved
    $after = Get-ProfileIndex $Current
    foreach ($key in $before.Keys | Sort-Object) {
        $old = $before[$key]
        $new = $after[$key]
        if (-not $new) {
            [pscustomobject]@{change='missing'; expected=$old; current=$null}
        } elseif ($old.version -cne $new.version -or $old.branch -cne $new.branch -or $old.source -cne $new.source) {
            [pscustomobject]@{change='changed'; expected=$old; current=$new}
        }
    }
    foreach ($key in $after.Keys | Sort-Object) {
        if (-not $before.ContainsKey($key)) { [pscustomobject]@{change='added'; expected=$null; current=$after[$key]} }
    }
}

function Write-DeveloperProfile {
    param([string]$Directory, $Snapshot, [string]$PreviousDigest)
    [void][IO.Directory]::CreateDirectory($Directory)
    $Directory = Get-ProfileFolder $Directory
    $path = Join-Path $Directory 'developer-profile.json'
    $backup = Join-Path $Directory 'developer-profile.previous.json'
    $temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($Snapshot | ConvertTo-Json -Depth 6) + [Environment]::NewLine)
    $stream = [IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {
        try {
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        [void](Read-DeveloperProfile $temp)
        if ($PreviousDigest) {
            if ((Get-AuditFileDigest $path) -cne $PreviousDigest) { throw 'concurrentUpdate' }
            if ([IO.File]::Exists($backup)) { [void](Read-DeveloperProfile $backup) }
            [IO.File]::Replace($temp,$path,$backup)
        } else {
            [IO.File]::Move($temp,$path)
        }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Invoke-DeveloperProfile {
    param(
        [ValidateSet('save','update','show','check')][string]$Action,
        [string]$Root, [string]$ProfileDirectory,
        [string]$ToolsFile = (Join-Path (Split-Path -Parent $PSScriptRoot) 'config/audit-tools.list'),
        [string]$UserHome = $HOME, [switch]$DryRun
    )
    $result = [pscustomobject]@{
        developerProfileVersion=1; action=$Action; status='error'; problem=$null
        counts=[ordered]@{}; differences=@(); exitCode=2
    }
    $stage = 'unsafePath'
    try {
        $folder = Get-ProfileFolder $ProfileDirectory
        $file = Join-Path $folder 'developer-profile.json'
        $digest = $null
        if ($DryRun -and $Action -notin 'save','update') { $result.problem='invalidAction'; return $result }
        if ($Action -eq 'save') {
            if ([IO.File]::Exists($file) -and -not $DryRun) { $result.problem='exists'; return $result }
        } else {
            if (-not [IO.File]::Exists($file)) { $result.problem='notFound'; return $result }
            $stage = 'invalidProfile'
            $digest = Get-AuditFileDigest $file
            $baseline = Read-DeveloperProfile $file
        }
        if ($Action -eq 'show') {
            $snapshot = $baseline
            $result | Add-Member -NotePropertyName profile -NotePropertyValue $baseline
            $result.status = 'listed'
        } else {
            $stage = 'invalidSources'
            $sources = Read-ProfileSourceConfig $folder $UserHome
            $stage = 'scanFailed'
            $entries = @(Get-ProfileInventory -Root $Root -UserHome $UserHome -ToolsFile $ToolsFile -Sources $sources -DryRun:$DryRun -ForCheck:($Action -eq 'check') |
                Sort-Object type,scope,name)
            [void](Get-ProfileIndex $entries)
            $snapshot = [pscustomobject]@{
                developerProfileVersion=1; capturedAtUtc=[DateTime]::UtcNow.ToString('o')
                toolVersion=[IO.File]::ReadAllText((Join-Path (Split-Path -Parent $PSScriptRoot) 'VERSION')).Trim()
                entries=$entries
            }
            if ($DryRun) {
                $result.status = 'preview'
            } else {
                if ($digest) { $result.differences = @(Compare-ProfileInventory $baseline.entries $entries) }
                if ($Action -eq 'check') {
                    $result.status = if ($result.differences.Count) { 'different' } else { 'unchanged' }
                } elseif ($digest -and -not $result.differences.Count) {
                    $result.status = 'unchanged'
                } else {
                    $stage = 'writeFailed'
                    Write-DeveloperProfile $folder $snapshot $digest
                    $result.status = if ($digest) { 'updated' } else { 'saved' }
                }
            }
        }
        foreach ($group in $snapshot.entries | Group-Object type) { $result.counts[$group.Name] = $group.Count }
        $result.exitCode = [int]($result.status -eq 'different')
    } catch {
        # Never pass parser messages, file paths or captured output to the CLI.
        $result.problem = $stage
        $result.differences = @()
    }
    return $result
}
