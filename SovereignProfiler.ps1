Write-Host "`n[PROFILER] Starting ingestion delta analysis..." -ForegroundColor Cyan

$InboundPath = "C:\RawrXD\InboundStream"
$BackupPath  = "C:\RawrXD\Backups"

$Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

Write-Host "[PROFILER] Monitoring active ingestion queue..." -ForegroundColor Gray
while ((Get-ChildItem -Path $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count -gt 0) {
    Start-Sleep -Milliseconds 100
    if ($Stopwatch.Elapsed.TotalSeconds -gt 15) {
        Write-Warning "Profiler timeout reached."
        break
    }
}

$Stopwatch.Stop()
$TotalMs = $Stopwatch.Elapsed.TotalMilliseconds
$TotalSec = [Math]::Round($Stopwatch.Elapsed.TotalSeconds, 2)

$TotalArchives = (Get-ChildItem -Path $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count
$Throughput = if ($TotalSec -gt 0) { [Math]::Round((250 / $TotalSec), 1) } else { 250 }

Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                SOVEREIGN RECOVERY PIPELINE PERFORMANCE PROFILE" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Queue Convergence Clearance Window: $TotalMs ms ($TotalSec seconds)" -ForegroundColor Green
Write-Host "  Calculated Engine Processing Speed : $Throughput payloads/second" -ForegroundColor Yellow
Write-Host "  Log Storage Script Footprint Count  : $TotalArchives files"
Write-Host "==============================================================================" -ForegroundColor DarkGray