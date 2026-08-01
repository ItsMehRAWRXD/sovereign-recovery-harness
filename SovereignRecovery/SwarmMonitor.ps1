# ==============================================================================
# SECTION 12: CONTINUOUS METRICS MONITOR & PROCESS LOOP
# ==============================================================================
Write-Host "`n[MONITOR] Starting real-time resource polling loop. Press 'Ctrl + C' to stop..." -ForegroundColor Yellow

$ProcessContext = Get-Process -Id $PID

try {
    while ($true) {
        $ProcessContext.Refresh()
        $CurrentCPU = [math]::Round($ProcessContext.CPU, 2)
        $CurrentMem = [math]::Round($ProcessContext.WorkingSet / 1MB, 2)
        $HandleCount = $ProcessContext.HandleCount

        $ActiveArchives = 0
        if (Test-Path "C:\RawrXD\Backups") {
            $ActiveArchives = (Get-ChildItem -Path "C:\RawrXD\Backups" -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count
        }

        $Timestamp = Get-Date -Format "HH:mm:ss"
        Write-Host "[$Timestamp] CPU: $CurrentCPU% | RAM: $CurrentMem MB | Handles: $HandleCount | Total Archives: $ActiveArchives" -ForegroundColor Cyan

        Start-Sleep -Seconds 3
    }
}
catch {
    Write-Host "`n[MONITOR] Polling loop safely disconnected." -ForegroundColor Green
}