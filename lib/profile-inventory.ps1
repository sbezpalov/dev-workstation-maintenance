# Inventory sources are deliberately narrow. Collect IDs, versions and
# provider hints only. Never copy a config, a manifest body or a command line.
function Get-ProfileEntry {
    param([string]$Type, [string]$Scope, [string]$Name, [string]$Version, [string]$Source, [string]$Branch)
    [pscustomobject]@{
        type=$Type; scope=$Scope; name=$Name; version=$Version; source=$Source; branch=$Branch
    }
}

function Get-ProfileRepository {
    param([string]$Git, [string]$Root, [string]$Scope, [string]$RefPrefix)
    $dir = Get-Item -LiteralPath $Root -Force -ErrorAction Stop
    if ($dir -isnot [IO.DirectoryInfo] -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'invalidRoot' }
    $dirs = if (Test-Path -LiteralPath (Join-Path $dir.FullName '.git')) { $dir }
        else { Get-ChildItem -LiteralPath $dir.FullName -Directory -Force -ErrorAction Stop }
    foreach ($child in $dirs) {
        if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $marker = Join-Path $child.FullName '.git'
        if (-not (Test-Path -LiteralPath $marker -ErrorAction Stop)) { continue }
        if (-not $Git -or [IO.File]::GetAttributes($marker) -band [IO.FileAttributes]::ReparsePoint) { throw 'invalidGit' }
        $base = @('-C',$child.FullName)
        $head = Invoke-AuditProcess $Git ($base + @('rev-parse','--show-prefix','--is-inside-work-tree','HEAD','--abbrev-ref','HEAD'))
        if ($head.code -eq 0 -and $head.output -cmatch '^\r?\ntrue\r?\n([a-f0-9]{40}|[a-f0-9]{64})\r?\n([^\r\n]+)\r?\n$') {
            $commit = $Matches[1]
            $branch = $Matches[2]
        } elseif ($head.output -match '^\r?\ntrue\r?\nHEAD\r?\n$') {
            $ref = Invoke-AuditProcess $Git ($base + @('symbolic-ref','-q','--short','HEAD'))
            if ($ref.code -ne 0) { throw 'invalidHead' }
            $commit = ''
            $branch = $ref.output.Trim()
        } else { throw 'invalidHead' }
        $origin = Invoke-AuditProcess $Git ($base + @('config','--local','--get','remote.origin.url'))
        if ($origin.code -notin 0,1) { throw 'invalidRemote' }
        $source = if ($origin.code -eq 1) { 'local' } else { 'manual' }
        # Only a plain GitHub slug can leave this function, never an arbitrary URL.
        if ($origin.output.TrimEnd() -cmatch '^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([a-zA-Z0-9-]+/[a-zA-Z0-9._-]+)/?$') {
            $source = 'github:' + ($Matches[1] -creplace '\.git$','')
        }
        Get-ProfileEntry repository $Scope $child.Name $commit $source $branch
        if ($RefPrefix) {
            $refs = Invoke-AuditProcess $Git ($base + @('for-each-ref','--format=%(refname)%09%(objectname)',$RefPrefix))
            if ($refs.code -ne 0 -or $refs.stderr) { throw 'invalidRef' }
            foreach ($line in $refs.output -split '\r?\n') {
                if (-not $line) { continue }
                if (-not $line.StartsWith($RefPrefix,[StringComparison]::Ordinal) -or
                    $line -cnotmatch '^([^\t]+)\t([a-f0-9]{40}|[a-f0-9]{64})$') { throw 'invalidRef' }
                Get-ProfileEntry ref "$Scope/$($child.Name)" $Matches[1].Substring($RefPrefix.Length) $Matches[2] $RefPrefix
            }
        }
    }
}

function Get-ProfileProductVersion {
    param([string]$Path)
    if ([IO.Path]::GetExtension($Path) -ne '.exe') { return }
    $product = [Diagnostics.FileVersionInfo]::GetVersionInfo($Path).ProductVersion
    if ($product -match '^(?:Release )?([0-9]+(?:\.[0-9]+){1,3})(?: @Commit: [a-f0-9]+)?$' -and $Matches[1] -ne '0.0.0.0') {
        return $Matches[1]
    }
}

function Get-ProfileApplication {
    param([string]$UserHome, [switch]$DryRun)
    $codex = Find-AuditApplication 'codex'
    if ($codex -match '[\\/]WindowsApps[\\/]OpenAI\.Codex_([0-9.]+)_') {
        Get-ProfileEntry application desktop Codex (Get-AuditNumericVersion $Matches[1]) manual
    }
    # Check known install locations only, without listing unrelated software.
    # Package IDs are installation hints, not proof of the original installer.
    $apps = @(
        'Cursor|Programs/cursor/Cursor.exe|Anysphere.Cursor'
        'Visual Studio Code|Programs/Microsoft VS Code/Code.exe|Microsoft.VisualStudioCode'
        'GitHub Desktop|GitHubDesktop/GitHubDesktop.exe|GitHub.GitHubDesktop'
        'Antigravity|Programs/Antigravity/Antigravity.exe|Google.Antigravity'
        'Antigravity IDE|Programs/Antigravity IDE/Antigravity IDE.exe|Google.AntigravityIDE'
        'Kimi|Programs/Kimi/Kimi.exe|'
        'Kimi Code|Kimi Code/Kimi Code.exe|MoonshotAI.KimiCodeDesktop'
        'Docker Desktop|Docker/Docker/Docker Desktop.exe|Docker.DockerDesktop'
        'Notepad++|Notepad++/notepad++.exe|Notepad++.Notepad++'
        'PuTTY|PuTTY/putty.exe|PuTTY.PuTTY'
        'WSL|WSL/wsl.exe|Microsoft.WSL'
    )
    $localDir = Join-Path $UserHome 'AppData/Local'
    foreach ($row in $apps) {
        $name,$relative,$package = $row -split '\|'
        foreach ($base in $localDir,$env:ProgramFiles) {
            if (-not $base) { continue }
            $path = Join-Path $base $relative
            if (-not [IO.File]::Exists($path)) { continue }
            $source = if ($package) { 'winget:' + $package } else { 'manual' }
            $version = if (-not $DryRun) { Get-ProfileProductVersion $path }
            Get-ProfileEntry application desktop $name $version $source
            break
        }
    }
}

function Get-ProfileCommand {
    param($Inventory, [string]$UserHome, $Sources, [switch]$DryRun)
    $known = @{}
    $hints = @{
        git='winget:Git.Git'; gh='winget:GitHub.cli'; pwsh='winget:Microsoft.PowerShell'
        go='winget:GoLang.Go'; code='winget:Microsoft.VisualStudioCode'; bun='winget:Oven-sh.Bun'
        node='manual:node'; python='manual:python'; docker='winget:Docker.DockerDesktop'
        npm='manual:node'; pnpm='npm:pnpm'; php='manual:php'; java='manual:jdk'
        winget='manual:AppInstaller'; ssh='manual:OpenSSH'; openclaw='npm:openclaw'
        uv='winget:astral-sh.uv'; dotnet='manual:dotnet'; cargo='manual:rustup'
        pipx='pip:pipx'; rg='manual:ripgrep'; deno='manual:deno'; rustup='manual:rustup'
    }
    foreach ($list in 'optional-apps.list','optional-cli.list') {
        $manager = if ($list -eq 'optional-apps.list') { 'winget' } else { 'npm' }
        foreach ($row in [IO.File]::ReadLines((Join-Path (Split-Path -Parent $PSScriptRoot) "config/$list"))) {
            if ($row -match '^INSTALL_[A-Z_]+\|([@a-z0-9._/-]+)\|[^|]*\|([a-z0-9._-]+)\|') {
                $hints[$Matches[2]] = "${manager}:$($Matches[1])"
            }
        }
    }
    $bin = Join-Path $UserHome '.local/bin'
    if ([IO.Directory]::Exists($bin)) {
        foreach ($file in Get-ChildItem -LiteralPath $bin -Force -File) {
            if ($file.Extension -in '.cmd','.bat','.exe','.ps1','' -and $file.BaseName -match '^[a-z0-9][a-z0-9._-]*$') {
                $known[$file.BaseName] = $file.FullName
            }
        }
    }
    foreach ($key in $Sources.commands.Keys) { $hints[$key] = $Sources.commands[$key] }
    $audited = @{}
    foreach ($tool in $Inventory.Tools) {
        if ($tool.type -eq 'skill' -or $tool.status -ne 'ok') { continue }
        $audited[$tool.name] = $true
        $probe = Invoke-AuditToolCheck $tool $Inventory -DryRun:$DryRun
        if ($probe.status -notin 'planned','passed','unsupported','outdated','unknownVersion') { throw 'failedProbe' }
        $version = if ($probe.version) { $probe.version } else { $probe.revision }
        Get-ProfileEntry $tool.type cli $tool.name $version $hints[$tool.name]
    }
    foreach ($name in $hints.Keys) {
        if (-not $audited[$name] -and -not $known[$name]) {
            $path = Find-AuditApplication $name
            if ($path) { $known[$name] = $path }
        }
    }
    foreach ($name in $known.Keys) {
        if ($audited[$name]) { continue }
        $path = $known[$name]
        $version = if (-not $DryRun) { Get-ProfileProductVersion $path }
        if ($name -eq 'go' -and -not $DryRun) {
            $versionFile = Join-Path ([IO.FileInfo]::new($path).Directory.Parent.FullName) 'VERSION'
            if ([IO.File]::Exists($versionFile) -and [IO.File]::ReadAllLines($versionFile)[0] -match '^go([0-9.]+)$') {
                $version = Get-AuditNumericVersion $Matches[1]
            }
        }
        if ($name -in 'npm','openclaw' -and -not $DryRun) {
            $manifest = Join-Path (Split-Path -Parent $path) "node_modules/$name/package.json"
            if ([IO.File]::Exists($manifest)) { $version = Get-AuditNumericVersion (Read-ProfileJson $manifest).version }
        }
        if ($path -match '[\\/]copilot-shim[\\/]') { $hints[$name] = 'local:vscode' }
        if ($path -match '[\\/]WindowsApps[\\/]OpenAI\.Codex[^\\/]*[\\/]') { $hints[$name] = 'local:codex' }
        Get-ProfileEntry command cli $name $version $hints[$name]
    }
}

function Get-ProfileSkill {
    param([string]$UserHome, $Roots, [switch]$DryRun)
    $locations = @('.agents/skills','.codex/skills','.codex/skills/.system','.claude/skills',
        '.cursor/skills','.cursor/skills-cursor','.gemini/skills','.gemini/antigravity/skills',
        '.gemini/antigravity-cli/skills','.config/opencode/skills','.kimi/skills')
    $labels = @($Roots.Keys | Sort-Object { $Roots[$_].Length } -Descending)
    foreach ($location in $locations) {
        $path = Join-Path $UserHome $location
        if (-not [IO.Directory]::Exists($path)) { continue }
        foreach ($dir in Get-ChildItem -LiteralPath $path -Directory -Force) {
            $source = 'local'
            if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                $source = 'linked'
                $target = [string](@($dir.Target)[0])
                if (-not $target -or $target -match '^[\\/]{2}') { continue }
                if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path $dir.Parent.FullName $target }
                $target = [IO.Path]::GetFullPath($target)
                foreach ($label in $labels) {
                    $prefix = $Roots[$label].TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
                    if (-not $target.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { continue }
                    $relative = $target.Substring($prefix.Length).Replace('\','/')
                    if ($relative -match '^[a-z0-9._/-]+$') { $source = $label + ':' + $relative }
                    break
                }
                $homePrefix = $UserHome.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
                if ($source -eq 'linked' -and -not $target.StartsWith($homePrefix,[StringComparison]::OrdinalIgnoreCase)) { continue }
            }
            $children = Join-Path $dir.FullName 'subskills'
            $manifests = @($dir)
            if ([IO.Directory]::Exists($children) -and -not ([IO.File]::GetAttributes($children) -band [IO.FileAttributes]::ReparsePoint)) {
                $manifests += @(Get-ChildItem -LiteralPath $children -Directory | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
            }
            foreach ($item in $manifests) {
                $file = Join-Path $item.FullName 'SKILL.md'
                if (-not [IO.File]::Exists($file) -or [IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { continue }
                $name = if ($dir.FullName -eq $item.FullName) { $dir.Name } else { "$($dir.Name)/subskills/$($item.Name)" }
                $revision = if (-not $DryRun) { 'sha256:' + (Get-AuditFileDigest $file).Substring(0,12) }
                $declared = Join-Path $item.FullName 'VERSION'
                if (-not $DryRun -and [IO.File]::Exists($declared) -and ([IO.FileInfo]$declared).Length -lt 128) {
                    $version = Get-AuditNumericVersion ([IO.File]::ReadAllText($declared))
                    if ($version) { $revision = "$version $revision" }
                }
                Get-ProfileEntry skill $location $name $revision $source
            }
        }
    }
}

function Get-ProfileIntegration {
    param([string]$UserHome)
    foreach ($location in '.vscode','.cursor','.antigravity-ide','.windsurf') {
        $file = Join-Path $UserHome "$location/extensions/extensions.json"
        if (-not [IO.File]::Exists($file)) { continue }
        foreach ($addon in @(Read-ProfileJson $file)) {
            if ($addon.identifier.id -match '^[a-z0-9_-]+\.[a-z0-9._-]+$') {
                Get-ProfileEntry extension $location $addon.identifier.id (Get-AuditNumericVersion $addon.version)
            }
        }
    }
    $servers = @{
        '.cursor/mcp.json'='cursor'; '.claude.json'='claude'; '.gemini/settings.json'='gemini'
        '.gemini/antigravity/mcp_config.json'='antigravity'; 'AppData/Roaming/Code/User/mcp.json'='vscode'
    }
    foreach ($relative in $servers.Keys) {
        $file = Join-Path $UserHome $relative
        if (-not [IO.File]::Exists($file)) { continue }
        $config = Read-ProfileJson $file
        $table = if ($servers[$relative] -eq 'vscode') { $config.servers } else { $config.mcpServers }
        foreach ($prop in $table.PSObject.Properties) {
            if ($prop.Name -match '^[a-z0-9_][a-z0-9._-]{0,99}$' -and $prop.Value.disabled -ne $true) {
                Get-ProfileEntry mcp $servers[$relative] $prop.Name
            }
        }
    }
    $file = Join-Path $UserHome '.codex/config.toml'
    if ([IO.File]::Exists($file)) {
        # Only top-level table names and boolean switches. Ignore nested env tables.
        $sections = [IO.File]::ReadAllText($file) -split '(?m)(?=^[ \t]*\[)'
        foreach ($section in $sections) {
            if ($section -match '^\s*\[mcp_servers\.["'']?([a-z0-9_-]+)["'']?\][ \t]*(?:#.*)?(?:\r?\n|$)') {
                $name = $Matches[1]
                if ($section -notmatch '(?m)^enabled\s*=\s*false\b') { Get-ProfileEntry mcp codex $name }
            } elseif ($section -match '^\s*\[plugins\.["'']([a-z0-9._-]+@[a-z0-9._-]+)["'']\]') {
                $name = $Matches[1]
                if ($section -match '(?m)^enabled\s*=\s*true\b') { Get-ProfileEntry plugin codex $name }
            }
        }
    }
}

function Get-ProfilePackage {
    param([string]$UserHome, [string]$Python)
    # Inspect installed manifests only. Do not run package managers or follow
    # dependency URLs, lockfiles, scripts or arbitrary nested node_modules.
    foreach ($location in 'AppData/Roaming/npm','.local/node-global') {
        $base = Join-Path $UserHome $location
        $modules = Join-Path $base 'node_modules'
        if (-not [IO.Directory]::Exists($modules)) { continue }
        $requested = $null
        if ($location -eq '.local/node-global') {
            $package = Join-Path $base 'package.json'
            if (-not [IO.File]::Exists($package)) { continue }
            $requested = @((Read-ProfileJson $package).dependencies.PSObject.Properties.Name)
        }
        foreach ($dir in Get-ChildItem -LiteralPath $modules -Directory) {
            if ($dir.Name.StartsWith('.') -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $packages = if ($dir.Name.StartsWith('@')) { Get-ChildItem -LiteralPath $dir.FullName -Directory } else { $dir }
            foreach ($packageDir in $packages) {
                if ($packageDir.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                $name = if ($dir.Name.StartsWith('@')) { "$($dir.Name)/$($packageDir.Name)" } else { $dir.Name }
                if ($name -notmatch '^(@[a-z0-9._-]+/)?[a-z0-9._-]+$' -or ($null -ne $requested -and $name -notin $requested)) { continue }
                $file = Join-Path $packageDir.FullName 'package.json'
                if (-not [IO.File]::Exists($file)) { continue }
                $manifest = Read-ProfileJson $file
                if ($manifest.name -eq $name) { Get-ProfileEntry npm $location $name (Get-AuditNumericVersion $manifest.version) }
            }
        }
    }
    $sites = @{}
    if ($Python) { $sites['default'] = Join-Path (Split-Path -Parent $Python) 'Lib/site-packages' }
    $pythonUser = Join-Path $UserHome 'AppData/Roaming/Python'
    if ([IO.Directory]::Exists($pythonUser)) {
        foreach ($installation in Get-ChildItem -LiteralPath $pythonUser -Directory -Filter 'Python*') {
            if ($installation.Name -match '^Python\d+t?$' -and -not ($installation.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                $sites["user/$($installation.Name)"] = Join-Path $installation.FullName 'site-packages'
            }
        }
    }
    $venvs = Join-Path $UserHome '.local/venvs'
    if ([IO.Directory]::Exists($venvs)) {
        foreach ($envDir in Get-ChildItem -LiteralPath $venvs -Directory) {
            if (-not ($envDir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                $sites["venv/$($envDir.Name)"] = Join-Path $envDir.FullName 'Lib/site-packages'
            }
        }
    }
    foreach ($site in $sites.Keys) {
        if (-not [IO.Directory]::Exists($sites[$site])) { continue }
        foreach ($dist in Get-ChildItem -LiteralPath $sites[$site] -Directory -Filter '*.dist-info') {
            if ($dist.Name -match '^([a-z0-9._]+)-([0-9][a-z0-9.+_-]*)\.dist-info$' -and [IO.File]::Exists((Join-Path $dist.FullName 'REQUESTED'))) {
                Get-ProfileEntry python $site $Matches[1] $Matches[2]
            }
        }
    }
}

function Get-ProfileInventory {
    param([string]$Root, [string]$UserHome, [string]$ToolsFile, $Sources, [switch]$DryRun, [switch]$ForCheck)
    $roots = $Sources.roots.Clone()
    $roots.workspace = (Get-Item -LiteralPath $Root -Force -ErrorAction Stop).FullName
    # Missing extra folders are expected on a new PC. Only a read-only
    # comparison can treat them as missing inventory and continue.
    $inventory = Read-AuditTools $ToolsFile $UserHome -CheckTools
    foreach ($label in $roots.Keys) {
        if ($ForCheck -and $label -ne 'workspace' -and -not (Test-Path -LiteralPath $roots[$label] -ErrorAction Stop)) { continue }
        Get-ProfileRepository $inventory.Git $roots[$label] $label $Sources.refs[$label]
    }
    Get-ProfileCommand $inventory $UserHome $Sources -DryRun:$DryRun
    Get-ProfileApplication $UserHome -DryRun:$DryRun
    Get-ProfileSkill $UserHome $roots -DryRun:$DryRun
    Get-ProfileIntegration $UserHome
    Get-ProfilePackage $UserHome $inventory.Python
}
