# ==============================================================================
# SECTION 38: SOVEREIGN SWARM AUTOMATED UNINSTALLATION & ENVIRONMENT PURGE
# ==============================================================================
Write-Host "`n[DECOMMISSION] Initiating enterprise cleanup and deep workspace purge..." -ForegroundColor Yellow

# 1. Force kill the standalone background API process and lingering node child runspaces
Write-Host "  -> Terminating background engine processes..." -ForegroundColor Gray
Get-Process -Name pwsh, powershell -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -like "*SovereignServerBackend*" -or $_.CommandLine -like "*SovereignOneClick*" -or $_.CommandLine -like "*SwarmTest*"
} | Stop-Process -Force -ErrorAction SilentlyContinue

# 2. Release asynchronous FileSystemWatcher event notification brokers system-wide
Write-Host "  -> Dropping background I/O event hooks..." -ForegroundColor Gray
Get-EventSubscriber -ErrorAction SilentlyContinue | Where-Object {
    $_.SourceIdentifier -like "Telemetry_*" -or $_.SourceIdentifier -eq "TelemetryDropped"
} | ForEach-Object {
    Unregister-Event -SourceIdentifier $_.SourceIdentifier -ErrorAction SilentlyContinue
}

# 3. Clean out legacy persistent scheduled task footprints if present
if (Get-ScheduledTask -TaskName "SovereignRuntimeOrchestrator" -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName "SovereignRuntimeOrchestrator" -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "  -> Erased persistent task scheduling variables." -ForegroundColor DarkGray
}

# 4. Safely delete the complete repository tree folder footprint from local storage
Write-Host "  -> Removing persistent drive log architectures..." -ForegroundColor Gray
if (Test-Path "C:\RawrXD") {
    Remove-Item -Path "C:\RawrXD" -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "     [PURGED] Successfully dropped folder footprint: C:\RawrXD" -ForegroundColor DarkGray
}

Clear-Host
Write-Host "==============================================================================" -ForegroundColor Green
Write-Host "       SOVEREIGN RECOVERY ENGINE HARNESS DISMANTLED CLEANLY" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor Green
Write-Host "Ecosystem closed. Workstation returned to baseline compliance." -ForegroundColor Green