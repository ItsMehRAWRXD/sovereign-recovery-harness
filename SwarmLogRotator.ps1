Write-Host "`n[LOG_ROTATION] Running master database retention pass..." -ForegroundColor Cyan

$ReportPath = "C:\RawrXD\swarm_aggregated_report.csv"
$MaxBytes = 20MB

if (Test-Path $ReportPath) {
    $FileItem = Get-Item -Path $ReportPath
    $SizeMB = [Math]::Round(($FileItem.Length / 1MB), 2)
    Write-Host "[LOG_ROTATION] Current ledger size: $SizeMB MB / 20.00 MB" -ForegroundColor Gray

    if ($FileItem.Length -ge $MaxBytes) {
        Write-Host "[LOG_ROTATION] Threshold reached. Rotating..." -ForegroundColor Yellow
        $Timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
        $Archived = "C:\RawrXD\swarm_aggregated_report_$Timestamp.csv"
        try {
            Move-Item -Path $ReportPath -Destination $Archived -Force -ErrorAction Stop
            Write-Host "  -> Archived: $Archived" -ForegroundColor Green
            New-Item -ItemType File -Path $ReportPath -Force | Out-Null
        } catch {
            Write-Host "  [ERROR] Failed to rotate: $_" -ForegroundColor Red
        }
    } else {
        Write-Host "[LOG_ROTATION] Storage compliant. No rotation needed." -ForegroundColor Green
    }
} else {
    Write-Host "[LOG_ROTATION] Report not initialized yet." -ForegroundColor DarkGray
}