# Disk cleanup orchestrator — modular cleanup for drive C:
# Config: config/cleanup.ini, config/cleanup.list
# i18n: ru-RU (system ru) | en-US (default)

[CmdletBinding()]
param(
    [switch]$DryRun,
    [ValidateSet('safe', 'developer', 'aggressive')]
    [string]$Tier,
    [ValidateSet('ru', 'en', 'ru-RU', 'en-US', 'auto', '')]
    [string]$Language
)

$ErrorActionPreference = 'Continue'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$LogDir = Join-Path -Path $ScriptDir -ChildPath 'logs'

. (Join-Path -Path $ScriptDir -ChildPath 'lib/i18n.ps1')

$projectIni = Join-Path -Path $ScriptDir -ChildPath 'config/project.ini'
$cleanupIni = Join-Path -Path $ScriptDir -ChildPath 'config/cleanup.ini'
$langPreference = if ($Language) { $Language } else { Get-ProjectLanguagePreference -ProjectIni $projectIni -FallbackIni $cleanupIni }
Initialize-ProjectLanguage -Override $langPreference
$script:CleanupLang = $ProjectLang

function Test-IsAdministrator {
    $principal = New-Object Security.Principal.WindowsPrincipal(
        [Security.Principal.WindowsIdentity]::GetCurrent()
    )
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Import-CleanupConfig {
    param([string]$IniPath = $cleanupIni)

    $settings = @{
        CLEANUP_TIER      = 'developer'
        LANGUAGE          = 'auto'
        RUN_CLEANMGR      = '1'
        CLEANMGR_SAGESET  = '65535'
        CLEAR_RECYCLE_BIN = '1'
        CLEAR_LOOSE_FILES = '1'
    }

    if (Test-Path -LiteralPath $IniPath) {
        Get-Content -LiteralPath $IniPath -Encoding UTF8 | ForEach-Object {
            $line = $_.Trim()
            if (-not $line -or $line.StartsWith('#')) { return }
            $parts = $line -split '=', 2
            if ($parts.Count -lt 2) { return }
            $value = ($parts[1] -split '#', 2)[0].Trim()
            $settings[$parts[0].Trim()] = $value
        }
    }

    if ($Tier) {
        $script:CleanupTier = $Tier.ToLowerInvariant()
    } else {
        $rawTier = ($settings['CLEANUP_TIER']).ToString().Trim().ToLowerInvariant()
        if ($rawTier -in @('safe', 'developer', 'aggressive')) {
            $script:CleanupTier = $rawTier
        } else {
            Write-CleanupLog (L 'config.invalid_tier' $settings['CLEANUP_TIER'])
            $script:CleanupTier = 'developer'
        }
    }

    $script:RunCleanmgr = ConvertTo-CleanupBoolean -Value $settings['RUN_CLEANMGR'] -Default $true

    $parsedSageset = 0
    $rawSageset = ($settings['CLEANMGR_SAGESET']).ToString().Trim()
    if ([int]::TryParse($rawSageset, [ref]$parsedSageset) -and $parsedSageset -ge 0 -and $parsedSageset -le 65535) {
        $script:CleanmgrSageset = $parsedSageset
    } else {
        Write-CleanupLog (L 'config.invalid_sageset' $rawSageset)
        $script:CleanmgrSageset = 65535
    }

    $script:ClearRecycleBin = ConvertTo-CleanupBoolean -Value $settings['CLEAR_RECYCLE_BIN'] -Default $true
    $script:ClearLooseFiles = ConvertTo-CleanupBoolean -Value $settings['CLEAR_LOOSE_FILES'] -Default $true
}

function Write-CleanupSummary {
    param(
        [long]$InitialFreeBytes,
        [long]$FinalFreeBytes
    )

    $diskDelta = if ($DryRun) { 0 } else { $FinalFreeBytes - $InitialFreeBytes }
    $drySuffix = if ($DryRun) { L 'summary.dry_run_suffix' } else { '' }

    Write-CleanupLog ''
    Write-CleanupLog '======================================'
    Write-CleanupLog (L 'summary.done')
    Write-CleanupLog (L 'summary.tier' $CleanupTier $drySuffix)

    if ($CleanupStats.Count -gt 0) {
        Write-CleanupLog ''
        Write-CleanupLog (L 'summary.by_category')
        $CleanupStats |
            Group-Object Category |
            ForEach-Object {
                $sum = ($_.Group | Measure-Object -Property FreedMB -Sum).Sum
                $catLabel = L "category.$($_.Name)"
                Write-CleanupLog (L 'summary.category_line' $catLabel ([math]::Round($sum, 2)))
            }
    }

    Write-CleanupLog ''
    Write-CleanupLog (L 'summary.tracked' (Format-SizeMB $CleanupFreedBytes))
    Write-CleanupLog (L 'summary.disk_delta' (Format-SizeMB $diskDelta) ([math]::Round($diskDelta / 1GB, 2)))
    Write-CleanupLog (L 'summary.free_on' $env:SystemDrive.TrimEnd(':') ([math]::Round($FinalFreeBytes / 1GB, 2)))
    if ($LogFile) {
        Write-CleanupLog (L 'summary.log' $LogFile)
    }
}

if (-not (Test-IsAdministrator) -and $DryRun) {
    Write-Host (L 'uac.dry_run_limited') -ForegroundColor Yellow
} elseif (-not (Test-IsAdministrator)) {
    Write-Host (L 'uac.need_admin') -ForegroundColor Yellow
    Write-Host (L 'uac.prompt') -ForegroundColor Yellow

    $hostExe = try { (Get-Process -Id $PID -ErrorAction Stop).Path } catch { 'powershell.exe' }
    if (-not $hostExe) { $hostExe = 'powershell.exe' }

    $quotedScript = '"' + ($PSCommandPath -replace '"', '\"') + '"'
    $elevateArgs = @(
        '-NoProfile',
        '-ExecutionPolicy', 'Bypass',
        '-File', $quotedScript
    )
    if ($Tier) { $elevateArgs += @('-Tier', $Tier) }
    $elevateArgs += @('-Language', $CleanupLang)

    try {
        $elevated = Start-Process -FilePath $hostExe -Verb RunAs -ArgumentList $elevateArgs -Wait -PassThru
        if ($null -ne $elevated -and $null -ne $elevated.ExitCode) {
            exit $elevated.ExitCode
        }
    } catch {
        Write-Host (L 'uac.cancelled') -ForegroundColor Red
        exit 1
    }
    exit 0
}

if (-not (Test-Path -LiteralPath $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

$timestamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$logCandidate = Join-Path -Path $LogDir -ChildPath "clean_disk_$timestamp.log"
$logIndex = 1
while (Test-Path -LiteralPath $logCandidate) {
    $logCandidate = Join-Path -Path $LogDir -ChildPath ("clean_disk_{0}_{1}.log" -f $timestamp, $logIndex)
    $logIndex++
}
$script:LogFile = $logCandidate
$script:DryRun = [bool]$DryRun
$script:CleanupStats = @()
$script:CleanupFreedBytes = 0

. (Join-Path -Path $ScriptDir -ChildPath 'lib/cleanup-common.ps1')
Import-CleanupConfig

. (Join-Path -Path $ScriptDir -ChildPath 'lib/cleanup-user.ps1')
. (Join-Path -Path $ScriptDir -ChildPath 'lib/cleanup-system.ps1')

$initialFree = Get-SystemDriveFreeBytes

Write-CleanupLog '============================================================'
Write-CleanupLog (L 'start.header' $env:SystemDrive)
if ($DryRun) { Write-CleanupLog (L 'start.dry_run') }
Write-CleanupLog (L 'start.tier' $CleanupTier)
Write-CleanupLog '============================================================'

Invoke-UserCleanup
Invoke-SystemCleanup

$finalFree = Get-SystemDriveFreeBytes
Write-CleanupSummary -InitialFreeBytes $initialFree -FinalFreeBytes $finalFree
