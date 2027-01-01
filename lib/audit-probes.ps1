# Only fixed offline recipes are eligible. Configuration supplies names and
# numeric thresholds, never a command line. Discard raw output after matching.
$script:AuditVersionPatterns = @{
    'git'        = '^git version (\S+)'
    'python'     = '^Python (\S+)'
    'node'       = '^v(\S+)'
    'pwsh'       = '^PowerShell (\S+)'
    'graphify'   = '^graphify (\S+)'
    'impeccable' = '^impeccable (\S+)'
}
$script:AuditHelpPatterns = @{
    'local-tools'          = '(?m)^docs-governance\s+.+SKILL\.md'
    'maintain-workstation' = 'maintain-dev-workstation\.cmd'
    'clean-disk'           = 'clean_disk\.cmd'
    'ecc'                  = 'ECC selective-install CLI'
    'graphify-mcp'         = 'usage: .*graphify(\.serve|-mcp)'
    'init-ai-tooling'      = 'usage: .*init_ai_tooling\.py'
    'init-repo-bootstrap'  = 'usage: .*init_repo_bootstrap\.py'
    'sync-ai-templates'    = 'usage: .*sync-templates\.py'
    'aio-lint'             = 'usage: .*aio_lint\.py'
    'cyberchef'            = 'CyberChef Local CLI Wrapper'
    'mosdns-kit'           = 'usage: .*mosdns_kit\.py release-pin'
}

function Get-AuditNumericVersion {
    param([string]$Value)
    if ($Value.Trim() -match '^v?([0-9]{1,9}(?:\.[0-9]{1,9}){1,3}(?:\.windows\.[0-9]+|[-+][0-9A-Za-z.-]{1,48})?)$') {
        return $Matches[1]
    }
}

function Get-AuditFileDigest {
    param([string]$Path)
    # Windows PowerShell launched by cmd may lack Get-FileHash in PSModulePath.
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::OpenRead($Path)
        try { $digest = $sha.ComputeHash($stream) }
        finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
    return [BitConverter]::ToString($digest).Replace('-','').ToLowerInvariant()
}

function Get-AuditEngineStatus {
    param([string]$Engine, [string]$Manifest, [string]$Version, [string]$Platform)
    if (-not [IO.File]::Exists($Engine)) { return 'engineMissing' }
    if (-not [IO.File]::Exists($Manifest)) { return 'engineMismatch' }
    $digest = Get-AuditFileDigest $Engine
    foreach ($line in [IO.File]::ReadLines($Manifest)) {
        $fields = $line.Trim() -split '\s+'
        if ($fields.Count -eq 3 -and $fields[0] -eq $Version -and
            $fields[1] -eq "impeccable-$Platform.exe" -and $fields[2] -eq $digest) { return 'passed' }
    }
    return 'engineMismatch'
}

function Get-AuditImpeccableStatus {
    param([string]$Path, [string]$Version)
    # --version is handled by the JS shim. --help can download an engine.
    # Resolve the optional package without loading it, then check the cache.
    $shim = Get-AuditLauncherTarget $Path
    if (-not $shim -or [IO.Path]::GetFileName($shim) -ne 'cli.js') { return 'unsupported' }
    $dir = [IO.FileInfo]::new($shim).Directory.Parent.Parent.FullName
    $node = Find-AuditApplication 'node'
    if (-not $node) { return 'failed' }
    $resolve = @'
const local = require('node:module').createRequire(process.argv[1]);
const target = 'windows-' + process.arch;
console.log(target);
try { console.log(local.resolve('@impeccable/cli-' + target + '/package.json')); } catch {}
'@
    $probe = Invoke-AuditProcess $node @('-e',($resolve -replace '\r?\n',' '),$shim) 10 -ToolProbe
    if ($probe.code -ne 0) { return 'failed' }
    $parts = $probe.output.Trim() -split '\r?\n'
    if ($parts[0] -notmatch '^windows-(x64|arm64)$') { return 'unsupported' }
    $homeDir = if ($env:IMPECCABLE_HOME) { $env:IMPECCABLE_HOME } else { Join-Path $HOME '.impeccable' }
    $engine = Join-Path $homeDir "bin/$Version/impeccable.exe"
    if ($parts.Count -eq 2) {
        $packageEngine = Join-Path (Split-Path -Parent $parts[1]) 'bin/impeccable.exe'
        if ([IO.File]::Exists($packageEngine)) { $engine = $packageEngine }
    }
    if ($env:IMPECCABLE_BIN) { $engine = $env:IMPECCABLE_BIN }
    return Get-AuditEngineStatus $engine (Join-Path $dir 'skill/scripts/engine-checksums.txt') $Version $parts[0]
}

function Test-AuditMinimum {
    param([string]$Version, [string]$Minimum)
    $current = ($Version -replace '(?:\.windows\.|[-+]).*$', '') -split '\.'
    $wanted = $Minimum -split '\.'
    for ($i = 0; $i -lt 4; $i++) {
        if ([int]$current[$i] -ne [int]$wanted[$i]) { return [int]$current[$i] -gt [int]$wanted[$i] }
    }
    return $Version -notmatch '^[0-9.]+-'
}

function Get-AuditSkillCheck {
    param([string]$Name, [string]$Path, $Check)
    $Check.method = 'manifest'
    $body = [IO.File]::ReadAllText($Path)
    if ($body -notmatch '(?s)\A---\r?\n(.+?)\r?\n---[ \t]*\r?\n(.+)$' -or -not $Matches[2].Trim()) { return }
    $front = $Matches[1]
    if ($front -notmatch '(?m)^name:[ \t]*["'']?([a-z0-9._-]+)["'']?[ \t]*\r?$' -or $Matches[1] -ne $Name) { return }
    if ($front -notmatch '(?m)^description:[ \t]*(?:[>|][-+]?[ \t]*\r?\n[ \t]+)?[^\s>|"'']') {
        if ($front -notmatch '(?m)^description:[ \t]*["''][^\s"'']') { return }
    }
    if ($front -match '(?m)^[ \t]*version:[ \t]*["'']?([^\s"'']+)') {
        $Check.version = Get-AuditNumericVersion $Matches[1]
    }
    $Check.status = 'passed'
}

function Get-AuditWrapperSetting {
    param([string]$Body, [string]$Key)
    if ($Body -match ('(?im)^(?:if not defined ' + $Key + ' )?set "' + $Key + '=([a-z]:[\\/][^"%\r\n]+)"\r?$')) {
        return $Matches[1]
    }
}

function Test-AuditGhidra {
    param([string]$Name, [string]$Path, $Check)
    # Do not start a GUI or open a project. Check the installed launcher and JVM.
    $Check.method = 'runtime'
    if ([IO.Path]::GetExtension($Path) -ne '.cmd') { $Check.status = 'unsupported'; return }
    $body = [IO.File]::ReadAllText($Path)
    $dir = if ($env:GHIDRA_INSTALL_DIR) { $env:GHIDRA_INSTALL_DIR } else { Get-AuditWrapperSetting $body 'GHIDRA_INSTALL_DIR' }
    $jdk = if ($env:JAVA_HOME) { $env:JAVA_HOME } else { Get-AuditWrapperSetting $body 'JAVA_HOME' }
    if (-not $dir -or -not $jdk) { return }
    $launcher = if ($Name -eq 'ghidra') { 'ghidraRun.bat' } else { 'support\analyzeHeadless.bat' }
    if (-not $body.Contains("%GHIDRA_INSTALL_DIR%\$launcher") -or -not [IO.File]::Exists((Join-Path $dir $launcher)) -or
        -not [IO.File]::Exists((Join-Path $dir 'support/LaunchSupport.jar'))) { return }
    $properties = [IO.File]::ReadAllText((Join-Path $dir 'Ghidra/application.properties'))
    if ($properties -match '(?m)^application\.version=(\S+)') { $Check.version = Get-AuditNumericVersion $Matches[1] }
    if (-not $Check.version -or $properties -notmatch '(?m)^application\.java\.min=(\d+)') { return }
    $min = [int]$Matches[1]
    $java = Join-Path $jdk 'bin/java.exe'
    if (-not [IO.File]::Exists($java)) { return }
    $result = Invoke-AuditProcess $java @('--version') 10 -ToolProbe
    if ($result.timeout) { $Check.status = 'timeout'; return }
    if ($result.code -ne 0 -or $result.output -notmatch '^(?:openjdk|java) (\d+)') { return }
    $major = [int]$Matches[1]
    if ($major -lt $min -or ($properties -match '(?m)^application\.java\.max=(\d+)' -and $major -gt [int]$Matches[1])) { return }
    $Check.status = 'passed'
}

function Get-AuditPackageVersion {
    param([string]$Name, [string]$Path, [string]$Target)
    if ($Name -eq 'cyberchef') {
        $body = [IO.File]::ReadAllText($Path)
        $dir = Get-AuditWrapperSetting $body 'CC_REPO'
        if ($dir) {
            $html = Get-AuditWrapperSetting $body 'CC_HTML'
            $node = Find-AuditApplication 'node'
            if (-not [IO.File]::Exists($html) -or -not $node) { throw 'missingRuntime' }
            $syntax = Invoke-AuditProcess $node @('--check',(Join-Path $dir 'src/node/repl.mjs')) 10 -ToolProbe
            if ($syntax.code -ne 0) { throw 'invalidRuntime' }
            $pkg = [IO.File]::ReadAllText((Join-Path $dir 'package.json')) | ConvertFrom-Json
            return Get-AuditNumericVersion $pkg.version
        }
    }
    if (-not $Target) { return }
    $dir = Split-Path -Parent $Target
    if ($Name -eq 'graphify-mcp') {
        $site = Join-Path (Split-Path -Parent $dir) 'Lib/site-packages'
        if ([IO.Directory]::Exists($site)) {
            $dist = @(Get-ChildItem -LiteralPath $site -Directory -Filter 'graphify*-*.dist-info' |
                Where-Object Name -Match '^graphifyy?-[0-9.]+\.dist-info$')
            if ($dist.Count -eq 1 -and $dist[0].Name -match '^graphifyy?-([0-9.]+)\.dist-info$') {
                return Get-AuditNumericVersion $Matches[1]
            }
        }
    }
    if ($Name -in @('ecc','mosdns-kit','sync-ai-templates')) { $dir = Split-Path -Parent $dir }
    if ($Name -in @('ecc','mosdns-kit','sync-ai-templates','maintain-workstation','clean-disk','init-ai-tooling','init-repo-bootstrap')) {
        $file = Join-Path $dir 'VERSION'
        if ([IO.File]::Exists($file)) { return Get-AuditNumericVersion ([IO.File]::ReadAllText($file)) }
    }
}

function Invoke-AuditToolCheck {
    param($Tool, $Inventory, [switch]$DryRun)
    $result = [pscustomobject]@{ status='failed'; method=$null; version=$null; revision=$null }
    if ($Tool.status -ne 'ok') { $result.status = 'skipped'; return $result }
    if ($DryRun) { $result.status = 'planned'; return $result }
    $name = $Tool.name
    $path = $Inventory.Locations["$($Tool.type)|$name"]
    $target = $path
    try {
        if ($Tool.type -eq 'skill') {
            Get-AuditSkillCheck $name $path $result
        } elseif ($name -in @('ghidra','ghidra-headless')) {
            Test-AuditGhidra $name $path $result
        } else {
            $executable = $path
            if ($Tool.type -eq 'script') {
                if (-not $Inventory.Python) { $result.status = 'skipped'; return $result }
                $result.method = 'help'
                $executable = $Inventory.Python
                $options = @('-E','-S','-B','-X','utf8',$path,'--help')
                $pattern = 'usage: .*audit-docs\.py'
            } elseif ($script:AuditVersionPatterns.ContainsKey($name)) {
                $result.method = 'version'
                $options = @('--version')
                $pattern = $script:AuditVersionPatterns[$name]
            } elseif ($script:AuditHelpPatterns.ContainsKey($name)) {
                $result.method = 'help'
                $pattern = $script:AuditHelpPatterns[$name]
                $options = switch ($name) {
                    'local-tools' { 'docs-governance' }
                    'mosdns-kit' { 'release-pin'; '--help' }
                    default { '--help' }
                }
                $target = Get-AuditLauncherTarget $path
                if ($name -in @('maintain-workstation','clean-disk')) {
                    $expected = if ($name -eq 'clean-disk') { 'clean_disk.cmd' } else { 'maintain-dev-workstation.cmd' }
                    if (-not $target -or [IO.Path]::GetFileName($target) -ne $expected) {
                        $result.status = 'unsupported'
                        return $result
                    }
                }
            } else {
                $result.status = 'unsupported'
                return $result
            }
            $run = Invoke-AuditProcess $executable $options 15 -ToolProbe
            if ($run.timeout) { $result.status = 'timeout'; return $result }
            if ($run.code -ne 0 -or $run.output.Trim() -notmatch $pattern) { return $result }
            if ($result.method -eq 'version') {
                $result.version = Get-AuditNumericVersion $Matches[1]
                if (-not $result.version) { return $result }
            } else {
                $result.version = Get-AuditPackageVersion $name $path $target
            }
            $result.status = 'passed'
            if ($name -eq 'impeccable' -and $env:OS -eq 'Windows_NT' -and $run.output -match '\(engine (\d+\.\d+\.\d+)\)') {
                $result.method = 'engine'
                $engineVersion = $Matches[1]
                $result | Add-Member -NotePropertyName expectedEngine -NotePropertyValue $engineVersion
                $result.status = Get-AuditImpeccableStatus $path $engineVersion
            }
        }
        if ($result.status -eq 'passed' -and -not $result.version -and $target) {
            $result.revision = 'sha256:' + (Get-AuditFileDigest $target).Substring(0,12)
        }
        if ($result.status -eq 'passed' -and $Tool.minimum) {
            if (-not $result.version) { $result.status = 'unknownVersion' }
            elseif (-not (Test-AuditMinimum $result.version $Tool.minimum)) { $result.status = 'outdated' }
        }
    } catch { $result.status = 'failed' }
    return $result
}
