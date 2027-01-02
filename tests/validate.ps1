[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]

function Assert-ProjectCondition {
    param(
        [bool]$Condition,
        [string]$Message
    )
    if (-not $Condition) {
        [void]$failures.Add($Message)
    }
}

function Get-RepoPath {
    param([string]$RelativePath)
    $current = $repoRoot
    foreach ($segment in ($RelativePath -split '[\\/]')) {
        if ($segment) {
            $current = Join-Path $current $segment
        }
    }
    return $current
}

function Get-DataLines {
    param([string]$Path)
    return @(Get-Content -LiteralPath $Path -Encoding UTF8 | Where-Object {
        $trimmed = $_.Trim()
        $trimmed -and -not $trimmed.StartsWith('#')
    })
}

function Get-IniSettings {
    param([string]$Path)
    $map = @{}
    foreach ($row in Get-DataLines $Path) {
        $parts = $row -split '=', 2
        if ($parts.Count -eq 2) {
            $val = ($parts[1] -split '#', 2)[0].Trim()
            $map[$parts[0].Trim()] = $val
        }
    }
    return $map
}

function Remove-TestLogFromOutput {
    param([string]$OutputText)
    $match = [regex]::Match($OutputText, '(?:Log saved to|Журнал сохранён):\s*(.+\.log)')
    if ($match.Success) {
        $logPath = $match.Groups[1].Value.Trim()
        if ($logPath -and (Test-Path -LiteralPath $logPath)) {
            Remove-Item -LiteralPath $logPath -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host '[validate] PowerShell syntax and encoding'
Get-ChildItem -LiteralPath $repoRoot -Recurse -Filter '*.ps1' | ForEach-Object {
    $tokens = $null
    $errors = $null
    [System.Management.Automation.Language.Parser]::ParseFile(
        $_.FullName,
        [ref]$tokens,
        [ref]$errors
    ) | Out-Null
    foreach ($parseError in @($errors)) {
        [void]$failures.Add("$($_.FullName):$($parseError.Extent.StartLineNumber): $($parseError.Message)")
    }

    $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
    $hasNonAscii = $false
    foreach ($b in $bytes) {
        if ($b -ge 0x80) {
            $hasNonAscii = $true
            break
        }
    }
    if ($hasNonAscii) {
        $hasUtf8Bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        Assert-ProjectCondition $hasUtf8Bom "PowerShell file with non-ASCII text must include UTF-8 BOM for Windows PowerShell 5.1: $($_.FullName)"
    }
}

Write-Host '[validate] CMD line endings'
Get-ChildItem -LiteralPath $repoRoot -Recurse -Filter '*.cmd' | ForEach-Object {
    $batchText = [System.IO.File]::ReadAllText($_.FullName)
    Assert-ProjectCondition (-not [regex]::IsMatch($batchText, '(?<!\r)\n')) "CMD file must use CRLF line endings: $($_.FullName)"
}

. (Get-RepoPath 'tests/public-index.ps1')
if (Test-Path -LiteralPath (Get-RepoPath '.git')) {
    Write-Information '[validate] Public Git index' -InformationAction Continue
    Assert-ProjectCondition (Test-PublicIndex $repoRoot) 'Check staged files for private data or local reports and verify Git is available. See SECURITY.md.'
}

Write-Information '[validate] Offline Git privacy checks' -InformationAction Continue
$guardPython = Get-PrivacyPython
if (-not $guardPython) { throw 'Validation requires Python 3.8+ on PATH.' }
& $guardPython -I -S -B (Get-RepoPath 'tests/test_public_guard.py') -q
Assert-ProjectCondition ($LASTEXITCODE -eq 0) 'Offline Git privacy tests failed.'

Write-Host '[validate] Version consistency'
$version = (Get-Content -LiteralPath (Get-RepoPath 'VERSION') -Raw).Trim()
$projectSettings = Get-IniSettings (Get-RepoPath 'config/project.ini')
$projectVersion = if ($projectSettings.ContainsKey('VERSION')) { $projectSettings['VERSION'] } else { '' }
Assert-ProjectCondition ($version -match '^\d+\.\d+\.\d+$') "VERSION is not SemVer: $version"
Assert-ProjectCondition ($version -eq $projectVersion) "VERSION ($version) differs from config/project.ini ($projectVersion)"
Assert-ProjectCondition ($projectSettings['LANGUAGE'] -in @('en', 'ru', 'auto')) "Invalid LANGUAGE in config/project.ini: $($projectSettings['LANGUAGE'])"
Assert-ProjectCondition ($projectSettings['WINGET_SCOPE'] -in @('machine', 'user', 'auto')) "Invalid WINGET_SCOPE in config/project.ini: $($projectSettings['WINGET_SCOPE'])"

foreach ($readmeRel in @('README.md', 'README.ru.md')) {
    $readmeText = Get-Content -LiteralPath (Get-RepoPath $readmeRel) -Encoding UTF8 -Raw
    Assert-ProjectCondition ($readmeText.Contains("version-$version-blue.svg")) "$readmeRel badge version does not match VERSION ($version)"
}

Write-Host '[validate] Localization parity and placeholders'
. (Get-RepoPath 'lib/i18n-data.ps1')
$ruKeys = @($ProjectMessages['ru'].Keys | Sort-Object)
$enKeys = @($ProjectMessages['en'].Keys | Sort-Object)
$keyDiff = @(Compare-Object -ReferenceObject $ruKeys -DifferenceObject $enKeys)
Assert-ProjectCondition ($keyDiff.Count -eq 0) "Russian and English localization keys differ: $($keyDiff | Out-String)"

foreach ($key in $enKeys) {
    if (-not $ProjectMessages['ru'].ContainsKey($key)) { continue }
    $enVal = $ProjectMessages['en'][$key]
    $ruVal = $ProjectMessages['ru'][$key]

    $enFmt = @([regex]::Matches($enVal, '\{\d+\}') | ForEach-Object { $_.Value } | Sort-Object -Unique)
    $ruFmt = @([regex]::Matches($ruVal, '\{\d+\}') | ForEach-Object { $_.Value } | Sort-Object -Unique)
    Assert-ProjectCondition (($enFmt -join ',') -eq ($ruFmt -join ',')) "Format placeholder mismatch for key '$key': en=[$($enFmt -join ',')] ru=[$($ruFmt -join ',')]"

    $enCmd = @([regex]::Matches($enVal, '![A-Z0-9_]+!') | ForEach-Object { $_.Value } | Sort-Object -Unique)
    $ruCmd = @([regex]::Matches($ruVal, '![A-Z0-9_]+!') | ForEach-Object { $_.Value } | Sort-Object -Unique)
    Assert-ProjectCondition (($enCmd -join ',') -eq ($ruCmd -join ',')) "CMD placeholder mismatch for key '$key': en=[$($enCmd -join ',')] ru=[$($ruCmd -join ',')]"
}

Write-Host '[validate] Package and CLI configuration'
$unsafeShellChars = '[&|;<>`$%!\r\n]'
$packageRows = Get-DataLines (Get-RepoPath 'config/packages.list')
$packageIds = New-Object System.Collections.Generic.List[string]
foreach ($row in $packageRows) {
    $parts = [regex]::Split($row, '\|')
    Assert-ProjectCondition ($parts.Count -ge 3 -and $parts.Count -le 4) "Invalid packages.list row: $row"
    if ($parts.Count -lt 3) { continue }
    Assert-ProjectCondition ($parts[0] -in @('upgrade', 'install', 'ensure')) "Invalid package action: $row"
    Assert-ProjectCondition (-not [string]::IsNullOrWhiteSpace($parts[1]) -and $parts[1] -notmatch $unsafeShellChars) "Missing or unsafe package ID: $row"
    if ($parts[0] -eq 'ensure') {
        Assert-ProjectCondition ($parts.Count -eq 4 -and $parts[3] -match '^[a-zA-Z0-9._-]+$') "ensure requires a safe probe: $row"
    }
    [void]$packageIds.Add($parts[1])
}
$duplicatePackageIds = @($packageIds | Group-Object | Where-Object Count -gt 1)
Assert-ProjectCondition ($duplicatePackageIds.Count -eq 0) "Duplicate package IDs: $($duplicatePackageIds.Name -join ', ')"

$optionalSettings = Get-IniSettings (Get-RepoPath 'config/optional.ini')
foreach ($optKey in $optionalSettings.Keys) {
    if ($optKey.StartsWith('INSTALL_') -or $optKey -eq 'OPENCLAW_ONBOARD') {
        Assert-ProjectCondition ($optionalSettings[$optKey] -in @('0', '1')) "Boolean flag in optional.ini must be 0 or 1: $optKey=$($optionalSettings[$optKey])"
    }
}
Assert-ProjectCondition ($optionalSettings['OPENCLAW_INSTALL_METHOD'] -in @('installer', 'npm')) "Invalid OPENCLAW_INSTALL_METHOD in optional.ini: $($optionalSettings['OPENCLAW_INSTALL_METHOD'])"
Assert-ProjectCondition ($optionalSettings['OPENROUTER_CLI_PACKAGE'] -match '^(@[a-zA-Z0-9._-]+/)?[a-zA-Z0-9._-]+(@[a-zA-Z0-9._-]+)?$') "Invalid OPENROUTER_CLI_PACKAGE in optional.ini: $($optionalSettings['OPENROUTER_CLI_PACKAGE'])"

$optionalRows = Get-DataLines (Get-RepoPath 'config/optional-apps.list')
$optionalIds = New-Object System.Collections.Generic.List[string]
foreach ($row in $optionalRows) {
    $parts = [regex]::Split($row, '\|')
    Assert-ProjectCondition ($parts.Count -eq 5) "Invalid optional-apps.list row: $row"
    if ($parts.Count -ne 5) { continue }
    Assert-ProjectCondition ($parts[0] -match '^INSTALL_[A-Z0-9_]+$') "Invalid optional app flag: $row"
    Assert-ProjectCondition ($optionalSettings.ContainsKey($parts[0])) "Optional flag is missing from optional.ini: $($parts[0])"
    Assert-ProjectCondition (-not [string]::IsNullOrWhiteSpace($parts[1]) -and $parts[1] -notmatch $unsafeShellChars) "Missing or unsafe optional app ID: $row"
    Assert-ProjectCondition ([string]::IsNullOrWhiteSpace($parts[3]) -or $parts[3] -match '^[a-zA-Z0-9._-]+$') "Unsafe optional app CLI probe: $row"
    Assert-ProjectCondition ([string]::IsNullOrWhiteSpace($parts[3]) -eq [string]::IsNullOrWhiteSpace($parts[4])) "Optional app CLI tool and command must both be present or absent: $row"
    if (-not [string]::IsNullOrWhiteSpace($parts[4])) {
        Assert-ProjectCondition ($parts[4].StartsWith("$($parts[3]) ") -and $parts[4] -notmatch $unsafeShellChars) "Unsafe optional app CLI command: $row"
    }
    [void]$optionalIds.Add($parts[1])
}
$duplicateOptionalIds = @($optionalIds | Group-Object | Where-Object Count -gt 1)
Assert-ProjectCondition ($duplicateOptionalIds.Count -eq 0) "Duplicate optional app IDs: $($duplicateOptionalIds.Name -join ', ')"

$optionalCliRows = Get-DataLines (Get-RepoPath 'config/optional-cli.list')
$optionalCliPackages = New-Object System.Collections.Generic.List[string]
foreach ($row in $optionalCliRows) {
    $parts = [regex]::Split($row, '\|')
    Assert-ProjectCondition ($parts.Count -eq 5) "Invalid optional-cli.list row: $row"
    if ($parts.Count -ne 5) { continue }
    Assert-ProjectCondition ($parts[0] -match '^INSTALL_[A-Z0-9_]+$') "Invalid optional CLI flag: $row"
    Assert-ProjectCondition ($optionalSettings.ContainsKey($parts[0])) "Optional CLI flag is missing from optional.ini: $($parts[0])"
    Assert-ProjectCondition ($parts[1] -match '^@[a-z0-9._-]+/[a-z0-9._-]+$') "Optional CLI must use a scoped official npm package: $row"
    Assert-ProjectCondition ($parts[3] -match '^[a-zA-Z0-9._-]+$') "Missing or unsafe optional CLI probe: $row"
    Assert-ProjectCondition ($parts[4].StartsWith("$($parts[3]) ") -and $parts[4] -notmatch $unsafeShellChars) "Unsafe optional CLI version command: $row"
    [void]$optionalCliPackages.Add($parts[1])
}
$duplicateOptionalCliPackages = @($optionalCliPackages | Group-Object | Where-Object Count -gt 1)
Assert-ProjectCondition ($duplicateOptionalCliPackages.Count -eq 0) "Duplicate optional CLI packages: $($duplicateOptionalCliPackages.Name -join ', ')"

Write-Host '[validate] Cleanup configuration and unit tests'
$cleanupIniSettings = Get-IniSettings (Get-RepoPath 'config/cleanup.ini')
Assert-ProjectCondition ($cleanupIniSettings['CLEANUP_TIER'] -in @('safe', 'developer', 'aggressive')) "Invalid CLEANUP_TIER in config/cleanup.ini"
$sagesetVal = 0
Assert-ProjectCondition ([int]::TryParse($cleanupIniSettings['CLEANMGR_SAGESET'], [ref]$sagesetVal) -and $sagesetVal -ge 0 -and $sagesetVal -le 65535) "Invalid CLEANMGR_SAGESET in config/cleanup.ini"
foreach ($boolKey in @('RUN_CLEANMGR', 'CLEAR_RECYCLE_BIN', 'CLEAR_LOOSE_FILES')) {
    Assert-ProjectCondition ($cleanupIniSettings[$boolKey] -in @('0', '1')) "Boolean flag in config/cleanup.ini must be 0 or 1: $boolKey"
}

foreach ($row in Get-DataLines (Get-RepoPath 'config/cleanup.list')) {
    $parts = [regex]::Split($row, '\|')
    Assert-ProjectCondition ($parts.Count -eq 4) "Invalid cleanup.list row: $row"
    if ($parts.Count -ne 4) { continue }
    Assert-ProjectCondition ($parts[0] -in @('safe', 'developer', 'aggressive')) "Invalid cleanup tier: $row"
    Assert-ProjectCondition ($parts[1] -in @('user', 'system')) "Invalid cleanup scope: $row"
    Assert-ProjectCondition ($parts[2] -notmatch '(^|[\\/])\.\.([\\/]|$)') "Cleanup path contains parent traversal: $row"
    if ($parts[1] -eq 'system') {
        Assert-ProjectCondition ($parts[2].StartsWith('%SystemRoot%\', [System.StringComparison]::OrdinalIgnoreCase)) "System cleanup path must be below %SystemRoot%: $row"
    }
    foreach ($language in @('ru', 'en')) {
        Assert-ProjectCondition ($ProjectMessages[$language].ContainsKey("target.$($parts[3])")) "Missing $language cleanup label for target.$($parts[3])"
    }
}

$script:ScriptDir = $repoRoot
$script:LogFile = $null
$script:DryRun = $false
$script:CleanupTier = 'safe'
. (Get-RepoPath 'lib/i18n.ps1')
Initialize-ProjectLanguage -Override 'en'
. (Get-RepoPath 'lib/cleanup-common.ps1')

$testCleanupRoot = Join-Path ([System.IO.Path]::GetTempPath()) 'dev-workstation-maintenance-test-root'
$testCleanupChild = Join-Path (Join-Path (Join-Path $testCleanupRoot 'AppData') 'Local') 'Temp'
$testCleanupEscape = Join-Path (Join-Path $testCleanupRoot '..') 'outside'
$testCleanupSiblingPrefix = "$($testCleanupRoot)Backup"
Assert-ProjectCondition (Test-PathWithinRoot -Path $testCleanupChild -Root $testCleanupRoot) 'Valid user cleanup path was rejected'
Assert-ProjectCondition (-not (Test-PathWithinRoot -Path $testCleanupEscape -Root $testCleanupRoot)) 'Parent traversal escaped a user profile root'
Assert-ProjectCondition (-not (Test-PathWithinRoot -Path $testCleanupRoot -Root $testCleanupRoot)) 'Cleanup root itself must not be accepted as a child path'
Assert-ProjectCondition (-not (Test-PathWithinRoot -Path $testCleanupSiblingPrefix -Root $testCleanupRoot)) 'Sibling prefix directory was falsely accepted as inside root'

Assert-ProjectCondition (ConvertTo-CleanupBoolean -Value '1' -Default $false) 'ConvertTo-CleanupBoolean failed for 1'
Assert-ProjectCondition (-not (ConvertTo-CleanupBoolean -Value '0' -Default $true)) 'ConvertTo-CleanupBoolean failed for 0'
Assert-ProjectCondition (ConvertTo-CleanupBoolean -Value 'true' -Default $false) 'ConvertTo-CleanupBoolean failed for true'
Assert-ProjectCondition (-not (ConvertTo-CleanupBoolean -Value 'false' -Default $true)) 'ConvertTo-CleanupBoolean failed for false'
Assert-ProjectCondition (ConvertTo-CleanupBoolean -Value 'unknown' -Default $true) 'ConvertTo-CleanupBoolean failed default fallback'

# i18n zero-value formatting and inline comment parsing
$zeroFormatted = Get-ProjectMsg -Key 'summary.tracked' -Format @(0)
Assert-ProjectCondition ($zeroFormatted -eq 'Tracked cleanup: 0 MB') "Zero-value i18n formatting failed: $zeroFormatted"

$sandboxRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("dwm-validate-" + [guid]::NewGuid().ToString('N'))
try {
    $iniPath = Join-Path $sandboxRoot 'inline.ini'
    $cacheDir = Join-Path $sandboxRoot 'cache'
    $nestedDir = Join-Path $cacheDir 'sub'
    $victimDir = Join-Path $sandboxRoot 'victim'
    New-Item -ItemType Directory -Path $nestedDir, $victimDir -Force | Out-Null
    [System.IO.File]::WriteAllText($iniPath, "LANGUAGE=ru # inline comment`r`n", (New-Object System.Text.UTF8Encoding $false))
    Assert-ProjectCondition ((Read-IniLanguageValue -IniFile $iniPath) -eq 'ru') 'Read-IniLanguageValue failed to strip inline comment'

    Set-Content -LiteralPath (Join-Path $cacheDir 'a.tmp') -Value ('a' * 1024)
    Set-Content -LiteralPath (Join-Path $nestedDir 'b.tmp') -Value ('b' * 2048)
    Set-Content -LiteralPath (Join-Path $victimDir 'keep.txt') -Value 'PROTECTED'

    $junctionPath = Join-Path $nestedDir 'reparse-link'
    $junctionCreated = $false
    if ($env:OS -eq 'Windows_NT') {
        try {
            New-Item -ItemType Junction -Path $junctionPath -Target $victimDir -ErrorAction Stop | Out-Null
            $junctionCreated = $true
        } catch {
            # Some restricted sandboxes disallow junction creation; regular cleanup checks still run
        }
    }

    $script:DryRun = $true
    $dryFreed = Clear-FolderSafely -Path $cacheDir -Label 'UnitTestCache'
    Assert-ProjectCondition ($dryFreed -eq 0) 'Dry-run cleanup reported freed bytes'
    Assert-ProjectCondition (Test-Path -LiteralPath (Join-Path $cacheDir 'a.tmp')) 'Dry-run deleted a file'

    $script:DryRun = $false
    $freed = Clear-FolderSafely -Path $cacheDir -Label 'UnitTestCache'
    Assert-ProjectCondition ($freed -ge 3072) "Cleanup freed bytes too low: $freed"
    Assert-ProjectCondition (-not (Test-Path -LiteralPath (Join-Path $cacheDir 'a.tmp'))) 'Cleanup failed to delete top-level file'
    Assert-ProjectCondition (-not (Test-Path -LiteralPath (Join-Path $nestedDir 'b.tmp'))) 'Cleanup failed to delete nested file'
    Assert-ProjectCondition (Test-Path -LiteralPath (Join-Path $victimDir 'keep.txt')) 'Victim file outside cleanup root was affected'

    if ($junctionCreated) {
        Assert-ProjectCondition (Test-PathHasReparsePoint -Path $junctionPath) 'Test-PathHasReparsePoint missed a directory junction'
        [System.IO.Directory]::Delete($junctionPath, $false)
    }
    Assert-ProjectCondition (-not (Test-PathHasReparsePoint -Path $victimDir)) 'Test-PathHasReparsePoint falsely flagged a normal directory'
} finally {
    if (Test-Path -LiteralPath $sandboxRoot) {
        Remove-Item -LiteralPath $sandboxRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($env:OS -eq 'Windows_NT' -and $env:ComSpec) {
    Write-Host '[validate] Windows CMD i18n round-trip'
    foreach ($lang in @('en', 'ru')) {
        $probeCmd = Join-Path ([System.IO.Path]::GetTempPath()) ("dwm-i18n-probe-$lang-" + [guid]::NewGuid().ToString('N') + '.cmd')
        $probeOut = Join-Path ([System.IO.Path]::GetTempPath()) ("dwm-i18n-probe-$lang-" + [guid]::NewGuid().ToString('N') + '.txt')
        try {
            $utf8NoBom = New-Object System.Text.UTF8Encoding $false
            $probeScript = @(
                '@echo off',
                'setlocal EnableExtensions EnableDelayedExpansion',
                'chcp 65001 >nul 2>&1',
                "set `"SCRIPT_DIR=$repoRoot\`"",
                "set `"PROJECT_LANGUAGE=$lang`"",
                'call "%SCRIPT_DIR%lib\i18n.cmd" init || exit /b 1',
                'setlocal DisableDelayedExpansion',
                "set I18N_ > `"$probeOut`""
            ) -join "`r`n"
            [System.IO.File]::WriteAllText($probeCmd, $probeScript, $utf8NoBom)
            & $env:ComSpec /d /c "`"$probeCmd`"" 2>&1 | Out-Null
            Assert-ProjectCondition ($LASTEXITCODE -eq 0) "lib/i18n.cmd init failed for language '$lang'"

            $actualVars = @{}
            if (Test-Path -LiteralPath $probeOut) {
                foreach ($line in Get-Content -LiteralPath $probeOut -Encoding UTF8) {
                    $eqIdx = $line.IndexOf('=')
                    if ($eqIdx -gt 0) {
                        $actualVars[$line.Substring(0, $eqIdx)] = $line.Substring($eqIdx + 1)
                    }
                }
            }
            foreach ($key in $ProjectMessages[$lang].Keys) {
                $varName = 'I18N_' + ($key -replace '\.', '_')
                $expected = $ProjectMessages[$lang][$key]
                $actual = if ($actualVars.ContainsKey($varName)) { $actualVars[$varName] } else { '<MISSING>' }
                Assert-ProjectCondition ($actual -ceq $expected) "CMD i18n round-trip mismatch [$lang] $varName : expected '$expected', got '$actual'"
            }
        } finally {
            Remove-Item -LiteralPath $probeCmd, $probeOut -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host '[validate] CMD integration and security smoke tests'
    $mainScript = Get-RepoPath 'maintain-dev-workstation.cmd'
    $mainHelp = & $env:ComSpec /d /c "`"$mainScript`" --help" 2>&1
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "maintain-dev-workstation.cmd --help failed with $LASTEXITCODE"
    $mainHelpText = $mainHelp -join "`n"
    Assert-ProjectCondition ($mainHelpText.Contains('--language en|ru|auto')) 'Main help has an invalid language option'
    Assert-ProjectCondition ($mainHelpText.Contains('--with-deepseek-harness')) 'Main help is missing DeepSeek Harness'
    foreach ($auditFlag in '--audit','--root','--docs','--strict','--json','--fetch','--check-remotes','--check-tools','--profile') {
        Assert-ProjectCondition ($mainHelpText.Contains($auditFlag)) "Main help is missing $auditFlag"
    }
    Assert-ProjectCondition (-not $mainHelpText.Contains('^^|')) 'Main help contains leaked caret escaping'
    Assert-ProjectCondition (-not $mainHelpText.Contains('""')) 'Main help contains doubled quotes'

    & $mainScript --unknown-flag 2>&1 | Out-Null
    Assert-ProjectCondition ($LASTEXITCODE -eq 2) "maintain-dev-workstation.cmd unknown flag should exit 2 (got $LASTEXITCODE)"

    $injOut = & $mainScript --language 'en&echo INJECTED' 2>&1
    Assert-ProjectCondition ($LASTEXITCODE -eq 2) "maintain-dev-workstation.cmd injection language should exit 2 (got $LASTEXITCODE)"
    Assert-ProjectCondition (-not (($injOut -join "`n") -match '(?m)^INJECTED\r?$')) 'maintain-dev-workstation.cmd executed injected command'

    $npmPrefOut = (& $mainScript --dry-run --skip-winget --skip-npm --skip-pip --with-openclaw --openclaw-npm 2>&1) -join "`n"
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "maintain-dev-workstation.cmd --openclaw-npm dry-run failed with $LASTEXITCODE"
    Assert-ProjectCondition ($npmPrefOut.Contains('npm.cmd install -g openclaw@latest')) '--openclaw-npm CLI flag was overridden by optional.ini'
    Assert-ProjectCondition (-not $npmPrefOut.Contains('install.ps1')) '--openclaw-npm still selected official installer'
    Remove-TestLogFromOutput $npmPrefOut

    $onboardOut = (& $mainScript --dry-run --skip-winget --skip-npm --skip-pip --with-openclaw --openclaw-onboard 2>&1) -join "`n"
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "maintain-dev-workstation.cmd --openclaw-onboard dry-run failed with $LASTEXITCODE"
    Assert-ProjectCondition ($onboardOut.Contains('powershell -c "irm https://openclaw.ai/install.ps1 | iex"')) 'OpenClaw dry-run message was corrupted or truncated'
    Remove-TestLogFromOutput $onboardOut

    $secretToken = 'sk-or-v1-validate!secret^777'
    $secretOut = (& $mainScript --dry-run --skip-winget --skip-npm --skip-pip --with-openrouter --openrouter-key $secretToken 2>&1) -join "`n"
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "maintain-dev-workstation.cmd --openrouter-key dry-run failed with $LASTEXITCODE"
    Assert-ProjectCondition ($secretOut.Contains('configured in this session')) 'OpenRouter session key was not detected'
    Assert-ProjectCondition (-not $secretOut.Contains('sk-or-v1-validate')) 'OpenRouter secret leaked to stdout'
    $logMatch = [regex]::Match($secretOut, 'Log saved to:\s*(.+\.log)')
    if ($logMatch.Success) {
        $secLog = $logMatch.Groups[1].Value.Trim()
        if (Test-Path -LiteralPath $secLog) {
            $secLogText = Get-Content -LiteralPath $secLog -Raw
            Assert-ProjectCondition (-not $secLogText.Contains('sk-or-v1-validate')) 'OpenRouter secret leaked to log file'
            Remove-Item -LiteralPath $secLog -Force -ErrorAction SilentlyContinue
        }
    }

    $env:INSTALL_WINDSURF = '1'
    try {
        $ambientOut = (& $mainScript --dry-run --skip-winget --skip-npm --skip-pip 2>&1) -join "`n"
        Assert-ProjectCondition ($LASTEXITCODE -eq 0) "maintain-dev-workstation.cmd ambient env test failed with $LASTEXITCODE"
        Assert-ProjectCondition (-not $ambientOut.Contains('Codeium.Windsurf')) 'Ambient INSTALL_WINDSURF env var leaked into maintenance run'
        Remove-TestLogFromOutput $ambientOut
    } finally {
        Remove-Item Env:INSTALL_WINDSURF -ErrorAction SilentlyContinue
    }

    $cleanupLauncher = Get-RepoPath 'clean_disk.cmd'
    $cleanupHelp = & $env:ComSpec /d /c "`"$cleanupLauncher`" --language ru --help" 2>&1
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "clean_disk.cmd --help failed with $LASTEXITCODE"
    Assert-ProjectCondition (($cleanupHelp -join "`n").Contains('Использование:')) 'Russian cleanup launcher help was not rendered'

    & $cleanupLauncher -Tier invalid 2>&1 | Out-Null
    Assert-ProjectCondition ($LASTEXITCODE -eq 2) "clean_disk.cmd invalid tier should exit 2 (got $LASTEXITCODE)"
    & $cleanupLauncher --language 'en&echo INJECTED' 2>&1 | Out-Null
    Assert-ProjectCondition ($LASTEXITCODE -eq 2) "clean_disk.cmd injection language should exit 2 (got $LASTEXITCODE)"

    $openClawInstaller = Get-RepoPath 'install-openclaw.cmd'
    $openClawHelp = & $env:ComSpec /d /c "`"$openClawInstaller`" --quick --language ru --help" 2>&1
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "install-openclaw.cmd --help failed with $LASTEXITCODE"
    Assert-ProjectCondition (($openClawHelp -join "`n").Contains('install-openclaw.cmd')) 'OpenClaw help was not rendered'
    & $openClawInstaller --language 'en&echo INJECTED' 2>&1 | Out-Null
    Assert-ProjectCondition ($LASTEXITCODE -eq 2) "install-openclaw.cmd injection language should exit 2 (got $LASTEXITCODE)"

    $registerScript = Get-RepoPath 'register-scheduled-task.cmd'
    $regHelp = & $env:ComSpec /d /c "`"$registerScript`" --help" 2>&1
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "register-scheduled-task.cmd --help failed with $LASTEXITCODE"
    Assert-ProjectCondition (($regHelp -join "`n").Contains('register-scheduled-task.cmd')) 'register-scheduled-task.cmd help was not rendered'
    $regDry = (& $env:ComSpec /d /c "`"$registerScript`" --dry-run" 2>&1) -join "`n"
    Assert-ProjectCondition ($LASTEXITCODE -eq 0) "register-scheduled-task.cmd --dry-run failed with $LASTEXITCODE"
    Assert-ProjectCondition ($regDry.Contains('"DevWorkstationMaintenance"') -and -not $regDry.Contains('!TASK_NAME!') -and -not $regDry.Contains('""')) "register-scheduled-task.cmd dry-run output malformed: $regDry"
    & $registerScript --language 'en&echo INJECTED' 2>&1 | Out-Null
    Assert-ProjectCondition ($LASTEXITCODE -eq 2) "register-scheduled-task.cmd injection language should exit 2 (got $LASTEXITCODE)"
}

Write-Host '[validate] Workspace audit with local fixtures'
& (Get-RepoPath 'tests/audit.ps1')
& (Get-RepoPath 'tests/profile.ps1')

if ($failures.Count -gt 0) {
    Write-Host ''
    Write-Host "Validation failed ($($failures.Count)):" -ForegroundColor Red
    $failures | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

Write-Host '[validate] All checks passed.' -ForegroundColor Green
# The final negative test deliberately returns 2. Report the suite result to
# callers that forward $LASTEXITCODE, including GitHub Actions.
exit 0
