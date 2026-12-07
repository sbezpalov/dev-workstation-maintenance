# Shared helpers for disk cleanup modules

if (-not $ScriptDir) { throw 'ScriptDir must be set before dot-sourcing cleanup-common.ps1' }

$CleanupTierRanks = @{
    safe       = 0
    developer  = 1
    aggressive = 2
}

$ExcludedUserFolders = @('Public', 'Default', 'Default User', 'All Users')
$LooseFilePatterns = @('*.tmp', '*.dmp', '*.crash')

function Write-CleanupLog {
    param([string]$Message)

    if ([string]::IsNullOrWhiteSpace($Message)) {
        Write-Host ''
        if ($LogFile) { Add-Content -LiteralPath $LogFile -Value '' -Encoding UTF8 }
        return
    }

    Write-Host $Message
    if ($LogFile) {
        Add-Content -LiteralPath $LogFile -Value $Message -Encoding UTF8
    }
}

function Format-SizeMB {
    param([long]$Bytes)
    return [math]::Round($Bytes / 1MB, 2)
}

function Get-SystemDriveFreeBytes {
    try {
        $drive = New-Object System.IO.DriveInfo $env:SystemDrive
        return [long]$drive.AvailableFreeSpace
    } catch {
        $driveName = $env:SystemDrive.TrimEnd(':')
        return [long](Get-PSDrive -Name $driveName -ErrorAction Stop).Free
    }
}

function Test-PathWithinRoot {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [string]$Root
    )

    try {
        $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
        $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
        $rootPrefix = $fullRoot + [System.IO.Path]::DirectorySeparatorChar
        return $fullPath.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)
    } catch {
        return $false
    }
}

function Test-PathHasReparsePoint {
    param([Parameter(Mandatory = $true)][string]$Path)

    try {
        $full = [System.IO.Path]::GetFullPath($Path)
        $root = [System.IO.Path]::GetPathRoot($full)
        $current = $full
        if ($root -and $current.Length -gt $root.Length) {
            $current = $current.TrimEnd('\', '/')
        }

        while ($current) {
            if (Test-Path -LiteralPath $current -ErrorAction SilentlyContinue) {
                $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
                if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    return $true
                }
            }

            if ($root -and [string]::Equals($current, $root, [System.StringComparison]::OrdinalIgnoreCase)) {
                break
            }

            $parent = [System.IO.Path]::GetDirectoryName($current)
            if (-not $parent -or [string]::Equals($parent, $current, [System.StringComparison]::OrdinalIgnoreCase)) {
                break
            }
            $current = $parent
        }
    } catch {
        return $true
    }

    return $false
}

function ConvertTo-CleanupBoolean {
    param(
        [object]$Value,
        [bool]$Default = $false
    )

    if ($null -eq $Value) { return $Default }
    if ($Value -is [bool]) { return $Value }
    $normalized = $Value.ToString().Trim().ToLowerInvariant()
    switch ($normalized) {
        '1'     { return $true }
        'true'  { return $true }
        'yes'   { return $true }
        'on'    { return $true }
        '0'     { return $false }
        'false' { return $false }
        'no'    { return $false }
        'off'   { return $false }
        default { return $Default }
    }
}

function Test-TierIncluded {
    param([string]$MinTier)

    if (-not $CleanupTierRanks.ContainsKey($MinTier)) { return $false }
    if (-not $CleanupTierRanks.ContainsKey($CleanupTier)) { return $false }
    return $CleanupTierRanks[$CleanupTier] -ge $CleanupTierRanks[$MinTier]
}

function Expand-SystemPath {
    param([string]$PathTemplate)

    $path = $PathTemplate
    $path = $path -replace '%SystemRoot%', $env:SystemRoot
    $path = $path -replace '%SystemDrive%', $env:SystemDrive
    return $path
}

function Get-FolderSizeBytes {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue)) {
        return 0
    }

    [long]$sum = 0
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($Path)

    while ($pending.Count -gt 0) {
        $current = $pending.Pop()
        Get-ChildItem -LiteralPath $current -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                return
            }
            if ($_.PSIsContainer) {
                $pending.Push($_.FullName)
            } else {
                $sum += $_.Length
            }
        }
    }

    return $sum
}

function Resolve-UserCleanupPaths {
    param(
        [string]$UserHome,
        [string]$PathTemplate
    )

    if ($PathTemplate -notmatch '\*') {
        $candidate = Join-Path -Path $UserHome -ChildPath $PathTemplate
        if (Test-PathWithinRoot -Path $candidate -Root $UserHome) {
            return @($candidate)
        }
        Write-CleanupLog (L 'skip.unsafe_path' $candidate)
        return @()
    }

    $starIndex = $PathTemplate.IndexOf('*')
    $leftPart = $PathTemplate.Substring(0, $starIndex)
    $rightPart = $PathTemplate.Substring($starIndex + 1).TrimStart('\')

    $lastSlash = $leftPart.LastIndexOf('\')
    if ($lastSlash -lt 0) {
        return @()
    }

    $parentRel = $leftPart.Substring(0, $lastSlash)
    $namePrefix = $leftPart.Substring($lastSlash + 1)

    $parentPath = Join-Path -Path $UserHome -ChildPath $parentRel
    if (-not (Test-PathWithinRoot -Path $parentPath -Root $UserHome)) {
        Write-CleanupLog (L 'skip.unsafe_path' $parentPath)
        return @()
    }
    if (-not (Test-Path -LiteralPath $parentPath -ErrorAction SilentlyContinue)) {
        return @()
    }

    $resolved = @()
    Get-ChildItem -LiteralPath $parentPath -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "${namePrefix}*" } |
        ForEach-Object {
            if ($rightPart) {
                $candidate = Join-Path -Path $_.FullName -ChildPath $rightPart
            } else {
                $candidate = $_.FullName
            }
            if (Test-PathWithinRoot -Path $candidate -Root $UserHome) {
                $resolved += $candidate
            } else {
                Write-CleanupLog (L 'skip.unsafe_path' $candidate)
            }
        }

    return $resolved
}

function Remove-DirectoryContentsSafely {
    param([Parameter(Mandatory = $true)][string]$RootPath)

    $walkStack = New-Object 'System.Collections.Generic.Stack[string]'
    $dirsToPrune = New-Object 'System.Collections.Generic.Stack[string]'
    $walkStack.Push($RootPath)

    while ($walkStack.Count -gt 0) {
        $currentDir = $walkStack.Pop()
        $entries = @(Get-ChildItem -LiteralPath $currentDir -Force -ErrorAction SilentlyContinue)
        foreach ($entry in $entries) {
            if (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                Write-CleanupLog (L 'skip.reparse_point' $entry.FullName)
                continue
            }

            if ($entry.PSIsContainer) {
                $walkStack.Push($entry.FullName)
                $dirsToPrune.Push($entry.FullName)
            } else {
                try {
                    Remove-Item -LiteralPath $entry.FullName -Force -ErrorAction Stop
                } catch {
                    # Locked files are skipped without aborting sibling removals
                }
            }
        }
    }

    while ($dirsToPrune.Count -gt 0) {
        $dir = $dirsToPrune.Pop()
        try {
            [System.IO.Directory]::Delete($dir, $false)
        } catch {
            # Non-empty (locked/reparse) directories are left intact
        }
    }
}

function Clear-FolderSafely {
    param(
        [string]$Path,
        [string]$Label
    )

    if (-not (Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue)) {
        Write-CleanupLog (L 'skip.not_found' $Label)
        return 0
    }

    if (Test-PathHasReparsePoint -Path $Path) {
        Write-CleanupLog (L 'skip.reparse_point' $Path)
        return 0
    }

    $sizeBefore = Get-FolderSizeBytes -Path $Path
    $sizeLabel = Format-SizeMB $sizeBefore

    if ($DryRun) {
        Write-CleanupLog (L 'dry_run.folder' $Label $Path $sizeLabel)
        return 0
    }

    Write-CleanupLog (L 'clean.folder' $Label $Path $sizeLabel)
    Remove-DirectoryContentsSafely -RootPath $Path

    $sizeAfter = Get-FolderSizeBytes -Path $Path
    $freed = [math]::Max(0, $sizeBefore - $sizeAfter)
    if ($freed -gt 0) {
        Write-CleanupLog (L 'ok.freed' $Label (Format-SizeMB $freed))
    }
    return [long]$freed
}

function Get-CleanupTargets {
    param([string]$Scope)

    $listFile = Join-Path -Path $ScriptDir -ChildPath 'config/cleanup.list'
    if (-not (Test-Path -LiteralPath $listFile)) {
        throw (L 'error.list_not_found' $listFile)
    }

    $targets = @()
    Get-Content -LiteralPath $listFile -Encoding UTF8 | ForEach-Object {
        $line = $_.Trim()
        if (-not $line -or $line.StartsWith('#')) { return }

        $parts = $line -split '\|', 4
        if ($parts.Count -lt 4) { return }

        $minTier = $parts[0].Trim().ToLowerInvariant()
        $itemScope = $parts[1].Trim().ToLowerInvariant()
        $path = $parts[2].Trim()
        $nameKey = $parts[3].Trim()

        if ($itemScope -ne $Scope) { return }
        if (-not (Test-TierIncluded -MinTier $minTier)) { return }

        $targets += [PSCustomObject]@{
            MinTier = $minTier
            Scope   = $itemScope
            Path    = $path
            NameKey = $nameKey
            Name    = (Get-CleanupTargetName -NameKey $nameKey)
        }
    }

    return $targets
}

function Test-UserProfileDirectory {
    param([string]$UserHome)

    $appDataPath = Join-Path -Path $UserHome -ChildPath 'AppData'
    $ntuserPath = Join-Path -Path $UserHome -ChildPath 'ntuser.dat'

    return (Test-Path -LiteralPath $appDataPath -ErrorAction SilentlyContinue) -or
           (Test-Path -LiteralPath $ntuserPath -ErrorAction SilentlyContinue)
}

function Get-UserProfilePaths {
    $usersRoot = Join-Path -Path $env:SystemDrive -ChildPath 'Users'
    $profiles = @{}

    if (-not (Test-Path -LiteralPath $usersRoot -ErrorAction SilentlyContinue)) {
        return @()
    }

    Get-ChildItem -LiteralPath $usersRoot -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -notin $ExcludedUserFolders -and
            (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0)
        } |
        ForEach-Object {
            if (Test-UserProfileDirectory -UserHome $_.FullName) {
                $profiles[$_.FullName.ToLowerInvariant()] = $_.FullName
            }
        }

    try {
        Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop |
            Where-Object {
                -not $_.Special -and
                $_.LocalPath -and
                (Test-PathWithinRoot -Path $_.LocalPath -Root $usersRoot)
            } |
            ForEach-Object {
                if ((Test-Path -LiteralPath $_.LocalPath -ErrorAction SilentlyContinue) -and
                    -not (Test-PathHasReparsePoint -Path $_.LocalPath)) {
                    $profiles[$_.LocalPath.ToLowerInvariant()] = $_.LocalPath
                }
            }
    } catch {
        # Non-elevated or restricted CIM sessions fall back to the C:\Users directory scan
    }

    return $profiles.Values | Sort-Object
}

function Add-CleanupStat {
    param(
        [string]$Category,
        [string]$Name,
        [long]$FreedBytes
    )

    if ($FreedBytes -le 0) { return }

    $script:CleanupStats += [PSCustomObject]@{
        Category = $Category
        Name     = $Name
        FreedMB  = (Format-SizeMB $FreedBytes)
    }
    $script:CleanupFreedBytes += $FreedBytes
}
