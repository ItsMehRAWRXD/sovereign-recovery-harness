# ==============================================================================
# SECTION 14: AUTOMATED HIGH-THROUGHPUT PERFORMANCE PROFILER & DELTA AUDIT
# ==============================================================================
Write-Host "`n[PROFILER] Starting ingestion delta analysis pass..." -ForegroundColor Cyan

$InboundPath = "C:\RawrXD\InboundStream"
$BackupPath  = "C:\RawrXD\Backups"

$Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

Write-Host "[PROFILER] Monitoring active ingestion queue convergence..." -ForegroundColor Gray
while ((Get-ChildItem -Path $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count -gt 0) {
    Start-Sleep -Milliseconds 100
    if ($Stopwatch.Elapsed.TotalSeconds -gt 15) {
        Write-Warning "Profiler timeout reached. Some background files may still be processing."
        break
    }
}

$Stopwatch.Stop()
$TotalMs = $Stopwatch.Elapsed.TotalMilliseconds
$TotalSec = [Math]::Round(($Stopwatch.Elapsed.TotalSeconds), 2)

$TotalHealedArchives = (Get-ChildItem -Path $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count
$ThroughputRatio = if ($TotalSec -gt 0) { [Math]::Round((250 / $TotalSec), 1) } else { 250 }

Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                SOVEREIGN RECOVERY PIPELINE PERFORMANCE PROFILE               " -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Total Parallel Stress Ingestions  : 250 Files"
Write-Host "  Queue Convergence Clearance Window: $TotalMs ms ($TotalSec seconds)" -ForegroundColor Green
Write-Host "  Calculated Engine Processing Speed : $ThroughputRatio payloads / second" -ForegroundColor Yellow
Write-Host "  Log Storage Script Footprint Count  : $TotalHealedArchives files archived"
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "[PROFILER] Performance audit pass complete." -ForegroundColor Green