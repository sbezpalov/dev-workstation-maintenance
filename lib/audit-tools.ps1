# Resolve inventory entries as data. Probe recipes live in audit-probes.ps1.
function Find-AuditApplication {
    param([string]$Name)
    foreach ($app in Get-Command -Name $Name -CommandType Application -All -ErrorAction SilentlyContinue) {
        if ($Name -in @('python','python3') -and $app.Source -match '[\\/]Microsoft[\\/]WindowsApps[\\/]') { continue }
        if ($env:OS -eq 'Windows_NT' -and $Name -in @('git','python','python3') -and $app.Extension -ne '.exe') { continue }
        return $app.Source
    }
}

function Find-AuditSkillFile {
    param([string]$UserHome, [string]$Name, [string]$File = 'SKILL.md')
    foreach ($folder in '.agents/skills', '.codex/skills') {
        $path = Join-Path $UserHome "$folder/$Name/$File"
        if ([IO.File]::Exists($path) -and ([IO.FileInfo]$path).Length -gt 0) { return $path }
    }
}

function Get-AuditLauncherTarget {
    param([string]$Path)
    if ([IO.Path]::GetExtension($Path) -ne '.cmd') { return $Path }
    if (([IO.FileInfo]$Path).Length -gt 4096) { return }
    $body = [IO.File]::ReadAllText($Path).Trim()
    if ($body -match '^(?:@echo off\s+)?(?:(?:call|node|python(?: -B)?)\s+)?"((?:[a-z]:|%USERPROFILE%)[\\/][^"%\r\n]+)"\s+%\*$') {
        return [Environment]::ExpandEnvironmentVariables($Matches[1])
    }
}

function Get-AuditCommandStatus {
    param([string]$Path)
    if (-not $Path) { return 'missing' }
    # Recognize simple one-line launchers only. Do not evaluate batch syntax
    # or expand arbitrary environment variables from their contents.
    if ([IO.Path]::GetExtension($Path) -eq '.cmd') {
        try {
            if (([IO.FileInfo]$Path).Length -eq 0) { return 'broken' }
            $target = Get-AuditLauncherTarget $Path
            if ($target -and -not [IO.File]::Exists($target)) { return 'broken' }
        } catch { return 'unreadable' }
    }
    return 'ok'
}

function Read-AuditTools {
    param([string]$ToolsFile, [string]$UserHome, [switch]$Docs, [switch]$CheckTools)
    $git = Find-AuditApplication 'git'
    $python = Find-AuditApplication 'python'
    if (-not $python) { $python = Find-AuditApplication 'python3' }
    $ecc = Find-AuditSkillFile $UserHome 'docs-governance' 'scripts/audit-docs.py'
    $tools = @(
        [pscustomobject]@{ type='command'; name='git'; required=$true; status=(Get-AuditCommandStatus $git) }
        [pscustomobject]@{ type='command'; name='python'; required=[bool]$Docs; status=(Get-AuditCommandStatus $python) }
        if ($Docs -or $CheckTools) {
            [pscustomobject]@{ type='script'; name='audit-docs.py'; required=[bool]$Docs; status=$(if ($ecc) { 'ok' } else { 'missing' }) }
        }
    )
    $locations = @{'command|git'=$git; 'command|python'=$python; 'script|audit-docs.py'=$ecc}
    $seen = @{'command|git'=$true; 'command|python'=$true}
    $items = foreach ($raw in Get-Content -LiteralPath $ToolsFile -Encoding UTF8 -ErrorAction Stop) {
        $row = $raw.Trim()
        if (-not $row -or $row.StartsWith('#')) { continue }
        if ($row -notmatch '^(required|optional)\|(command|skill)\|([a-z0-9][a-z0-9._-]*)(?:\|([0-9]{1,9}(?:\.[0-9]{1,9}){1,3}))?$') { throw 'invalidTools' }
        $required = $Matches[1] -eq 'required'
        $kind = $Matches[2].ToLowerInvariant()
        $name = $Matches[3]
        $minimum = $Matches[4]
        if ($seen.ContainsKey("$kind|$name")) { throw 'invalidTools' }
        $seen["$kind|$name"] = $true
        $path = if ($kind -eq 'command') { Find-AuditApplication $name } else { Find-AuditSkillFile $UserHome $name }
        $locations["$kind|$name"] = $path
        $status = if ($kind -eq 'command') { Get-AuditCommandStatus $path }
            elseif ($path) { 'ok' } else { 'missing' }
        [pscustomobject]@{ type=$kind; name=$name; required=$required; status=$status; minimum=$minimum }
    }
    [pscustomobject]@{ Tools=$tools + @($items); Git=$git; Python=$python; Ecc=$ecc; Locations=$locations }
}
