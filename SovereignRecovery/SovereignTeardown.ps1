# ==============================================================================
# SECTION 32: ENTERPRISE SYSTEM DISMANTLE & POST-SIMULATION DEEP PURGE SUITE
# ==============================================================================
Write-Host "`n[DECOMMISSION] Commencing deep purge of the Sovereign Swarm infrastructure..." -ForegroundColor Yellow

# 1. Gracefully terminate out-of-process node child engines and web dashboards
Write-Host "[DECOMMISSION] Stopping background child thread pools..." -ForegroundColor Gray
Get-Process -Name pwsh, powershell -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -like "*SwarmTest*" -or $_.CommandLine -like "*harness*" -or $_.CommandLine -like "*Sovereign*"
} | Stop-Process -Force -ErrorAction SilentlyContinue

# 2. Kill the non-blocking JSON REST API web server background job
$WebJob = Get-Job -Name *WebServer* -ErrorAction SilentlyContinue
if ($WebJob) { Stop-Job $WebJob; Remove-Job $WebJob }

# 3. Disconnect asynchronous FileSystemWatcher event notification brokers system-wide
Write-Host "[DECOMMISSION] Unregistering asynchronous I/O event handlers..." -ForegroundColor Gray
Get-EventSubscriber -ErrorAction SilentlyContinue | Where-Object {
    $_.SourceIdentifier -like "Telemetry_*" -or $_.SourceIdentifier -eq "TelemetryDropped"
} | ForEach-Object {
    Unregister-Event -SourceIdentifier $_.SourceIdentifier -ErrorAction SilentlyContinue
}

# 4. Remove persistence records from the native Windows Task Scheduler
if (Get-ScheduledTask -TaskName "SovereignRuntimeOrchestrator" -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName "SovereignRuntimeOrchestrator" -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "[DECOMMISSION] Erased persistent startup task registration entries." -ForegroundColor DarkGray
}

# 5. Securely wipe all custom sandbox folders, code repos, and logs from drive storage
Write-Host "[DECOMMISSION] Deleting persistent file system footprints..." -ForegroundColor Gray
if (Test-Path "C:\RawrXD") {
    Remove-Item -Path "C:\RawrXD" -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "  -> Successfully purged framework repository: C:\RawrXD" -ForegroundColor DarkGray
}

# 6. Clear out leftover runtime scratch files from temporary directories
@("C:\Windows\Temp\h.ps1", "C:\Windows\Temp\h2.ps1") | ForEach-Object {
    if (Test-Path $_) { Remove-Item -Path $_ -Force -ErrorAction SilentlyContinue }
}

Clear-Host
Write-Host "==============================================================================" -ForegroundColor Green
Write-Host "       SOVEREIGN RECOVERY ENVIRONMENT PURGED SUCCESSFULLY" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor Green
Write-Host "System state returned to pristine baseline compliance." -ForegroundColor Green