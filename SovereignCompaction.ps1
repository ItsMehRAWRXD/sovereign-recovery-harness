Write-Host "`n[COMPACTION] Running backup log retention pass..." -ForegroundColor Cyan

$LocalSiemLog = "C:\RawrXD\sovereign_local_siem.log"
$MaxSize = 10MB

if (Test-Path $LocalSiemLog) {
    $FileItem = Get-Item -Path $LocalSiemLog
    $SizeMB = [Math]::Round(($FileItem.Length / 1MB), 2)
    Write-Host "[COMPACTION] Current SIEM log size: $SizeMB MB / 10.00 MB" -ForegroundColor Gray

    if ($FileItem.Length -ge $MaxSize) {
        Write-Host "[COMPACTION] Threshold reached. Rotating..." -ForegroundColor Yellow
        $Timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
        $Archived = "C:\RawrXD\sovereign_local_siem_$Timestamp.log"
        try {
            Move-Item -Path $LocalSiemLog -Destination $Archived -Force -ErrorAction Stop
            Write-Host "  -> Frozen: $Archived" -ForegroundColor Green
            New-Item -ItemType File -Path $LocalSiemLog -Force | Out-Null
        } catch {
            Write-Host "  [ERROR] Failed to rotate: $_" -ForegroundColor Red
        }
    } else {
        Write-Host "[COMPACTION] Storage compliant." -ForegroundColor Green
    }
} else {
    Write-Host "[COMPACTION] Log not initialized." -ForegroundColor DarkGray
}

# Also rotate backup directory if over 50 files
$BackupDir = "C:\RawrXD\Backups"
if (Test-Path $BackupDir) {
    $Files = Get-ChildItem -Path $BackupDir -Filter "patch_rec_#*.ps1" | Sort-Object LastWriteTime -Descending
    if ($Files.Count -gt 50) {
        Write-Host "[COMPACTION] Backup threshold exceeded ($($Files.Count)/50). Rotating..." -ForegroundColor Yellow
        $FilesToDrop = $Files | Select-Object -Skip 50
        foreach ($Old in $FilesToDrop) {
            try { Remove-Item -Path $Old.FullName -Force -ErrorAction Stop } catch {}
        }
        Write-Host "  -> Purged $($FilesToDrop.Count) old archives." -ForegroundColor DarkGray
    }
}