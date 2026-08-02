# ==============================================================================
# SECTION 42: SOVEREIGN RECOVERY MANAGER - DISASTER RECOVERY & RESTORE GATE
# ==============================================================================
function Invoke-SovereignRecovery {
    param(
        [string]$BackupDir = "C:\RawrXD\Backups",
        [string]$RestoreTarget = "C:\RawrXD\Restored",
        [int]$MaxRestore = 0
    )

    if (-not (Test-Path $BackupDir)) {
        Write-Host "[RECOVERY] No backup directory found. Nothing to recover." -ForegroundColor Yellow
        return
    }

    if (-not (Test-Path $RestoreTarget)) {
        New-Item -ItemType Directory -Path $RestoreTarget -Force | Out-Null
    }

    $Backups = Get-ChildItem -Path $BackupDir -Filter "patch_rec_#*.ps1" | Sort-Object LastWriteTime -Descending
    if ($MaxRestore -gt 0) { $Backups = $Backups | Select-Object -First $MaxRestore }

    if ($Backups.Count -eq 0) {
        Write-Host "[RECOVERY] No backup archives available for restoration." -ForegroundColor Yellow
        return
    }

    Write-Host "[RECOVERY] Commencing recovery of $($Backups.Count) archives to $RestoreTarget" -ForegroundColor Cyan

    $RestoredCount = 0
    $FailedCount = 0

    foreach ($Backup in $Backups) {
        $DestPath = Join-Path $RestoreTarget $Backup.Name
        try {
            Copy-Item -Path $Backup.FullName -Destination $DestPath -Force -ErrorAction Stop
            $RestoredCount++
        } catch {
            $FailedCount++
            Write-Host "  [FAIL] Could not restore $($Backup.Name): $_" -ForegroundColor Red
        }
    }

    Write-Host "`n[RECOVERY] Restoration complete: $RestoredCount restored, $FailedCount failed" -ForegroundColor Green
}

function Invoke-SovereignRollback {
    param(
        [string]$BackupDir = "C:\RawrXD\Backups",
        [string]$TargetScript = $null
    )

    if (-not $TargetScript) {
        Write-Host "[ROLLBACK] No target script specified. Aborting rollback." -ForegroundColor Yellow
        return
    }

    $Backups = Get-ChildItem -Path $BackupDir -Filter "patch_rec_#*.ps1" | Sort-Object LastWriteTime -Descending
    if ($Backups.Count -eq 0) {
        Write-Host "[ROLLBACK] No backup archives available for rollback." -ForegroundColor Yellow
        return
    }

    $Latest = $Backups[0]
    Write-Host "[ROLLBACK] Rolling back $TargetScript from $($Latest.Name)..." -ForegroundColor Cyan

    try {
        $Content = Get-Content -Path $Latest.FullName -Raw
        $Content | Out-File -FilePath $TargetScript -Encoding utf8 -Force
        Write-Host "[ROLLBACK] Successfully restored $TargetScript from latest archive." -ForegroundColor Green
    } catch {
        Write-Host "[ROLLBACK] Failed to rollback: $_" -ForegroundColor Red
    }
}