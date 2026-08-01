# ==============================================================================
# SECTION 31: AUTOMATED HISTORICAL LOG ROTATION & CSV COMPRESSION ENGINE
# ==============================================================================
Write-Host "`n[LOG_ROTATION] Running master database retention pass..." -ForegroundColor Cyan

$ReportPath = "C:\RawrXD\swarm_aggregated_report.csv"
$MaxBytes = 20MB

if (Test-Path $ReportPath) {
    $FileItem = Get-Item -Path $ReportPath
    $SizeMB = [Math]::Round(($FileItem.Length / 1MB), 2)
    Write-Host "[LOG_ROTATION] Current master ledger size: $SizeMB MB / 20.00 MB" -ForegroundColor Gray

    if ($FileItem.Length -ge $MaxBytes) {
        Write-Host "[LOG_ROTATION] File threshold reached. Compacting legacy metrics..." -ForegroundColor Yellow
        $Timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
        $ArchivedPath = "C:\RawrXD\swarm_aggregated_report_$Timestamp.csv"
        try {
            Move-Item -Path $ReportPath -Destination $ArchivedPath -Force -ErrorAction Stop
            Write-Host "  -> Successfully frozen archive block: $ArchivedPath" -ForegroundColor Green
            New-Item -ItemType File -Path $ReportPath -Force | Out-Null
        } catch {
            Write-Host "CRITICAL COMPACT EXCEPTION: Failed to cycle CSV ledger: $_" -ForegroundColor Red
        }
    } else {
        Write-Host "[LOG_ROTATION] Storage footprint compliant. Skipping rotation." -ForegroundColor Green
    }
} else {
    Write-Host "[LOG_ROTATION] Target report ledger not initialized yet. Verification pass deferred." -ForegroundColor DarkGray
}