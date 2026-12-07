# User profile cleanup — reads config/cleanup.list (scope: user)

function Invoke-UserCleanup {
    $targets = Get-CleanupTargets -Scope 'user'
    $profiles = @(Get-UserProfilePaths)

    Write-CleanupLog ''
    Write-CleanupLog (L 'user.profile_cleanup')

    if ($profiles.Count -eq 0) {
        Write-CleanupLog (L 'user.no_profiles')
        return
    }

    Write-CleanupLog (L 'user.profiles_count' $profiles.Count $CleanupTier)

    foreach ($userHome in $profiles) {
        Write-CleanupLog ''
        Write-CleanupLog "--- $userHome ---"

        foreach ($target in $targets) {
            $paths = Resolve-UserCleanupPaths -UserHome $userHome -PathTemplate $target.Path
            foreach ($path in $paths) {
                $freed = Clear-FolderSafely -Path $path -Label $target.Name
                Add-CleanupStat -Category 'user' -Name $target.Name -FreedBytes $freed
            }
        }

        if ($ClearLooseFiles) {
            if (Test-PathHasReparsePoint -Path $userHome) {
                Write-CleanupLog (L 'skip.reparse_point' $userHome)
            } elseif ($DryRun) {
                Write-CleanupLog (L 'user.loose_dry')
            } else {
                Write-CleanupLog (L 'user.loose_clean')
                [long]$looseFreed = 0
                foreach ($pattern in $LooseFilePatterns) {
                    Get-ChildItem -LiteralPath $userHome -Filter $pattern -File -Force -ErrorAction SilentlyContinue |
                        ForEach-Object {
                            if (($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                                Write-CleanupLog (L 'skip.reparse_point' $_.FullName)
                                return
                            }
                            $fileSize = [long]$_.Length
                            try {
                                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
                                $looseFreed += $fileSize
                            } catch {
                                # Locked files are skipped
                            }
                        }
                }
                if ($looseFreed -gt 0) {
                    $looseLabel = Get-CleanupTargetName -NameKey 'loose_files'
                    Write-CleanupLog (L 'ok.freed' $looseLabel (Format-SizeMB $looseFreed))
                    Add-CleanupStat -Category 'user' -Name $looseLabel -FreedBytes $looseFreed
                }
            }
        }
    }
}
