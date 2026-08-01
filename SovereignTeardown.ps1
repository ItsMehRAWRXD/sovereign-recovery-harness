Write-Host "`n[TEARDOWN] Initiating total platform decommissioning pass..." -ForegroundColor Yellow

# 1. Terminate out-of-process swarm instances
Write-Host "[TEARDOWN] Terminating isolated node thread pools..." -ForegroundColor Gray
Get-Process -Name pwsh, powershell -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -like "*SwarmTest*" -or
    $_.CommandLine -like "*SovereignOrchestrator*" -or
    $_.CommandLine -like "*SovereignServerBackend*" -or
    $_.CommandLine -like "*harness*"
} | Stop-Process -Force -ErrorAction SilentlyContinue

# 2. Unhook event subscribers
Write-Host "[TEARDOWN] Disconnecting background I/O event brokers..." -ForegroundColor Gray
Get-EventSubscriber -ErrorAction SilentlyContinue | Where-Object {
    $_.SourceIdentifier -like "Telemetry_*" -or $_.SourceIdentifier -eq "TelemetryDropped"
} | ForEach-Object {
    Unregister-Event -SourceIdentifier $_.SourceIdentifier -ErrorAction SilentlyContinue
}

# 3. Remove scheduled task
if (Get-ScheduledTask -TaskName "SovereignRuntimeOrchestrator" -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName "SovereignRuntimeOrchestrator" -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "  -> Erased persistent task registration." -ForegroundColor DarkGray
}

# 4. Clean PSModulePath
$CurrentPaths = [Environment]::GetEnvironmentVariable("PSModulePath", "User")
if ($CurrentPaths) {
    $Cleaned = ($CurrentPaths -split ";" | Where-Object { $_ -ne "C:\RawrXD" -and $_ -ne "" }) -join ";"
    [Environment]::SetEnvironmentVariable("PSModulePath", $Cleaned, "User")
}

# 5. Purge workspace
Write-Host "[TEARDOWN] Purging temporary sandbox storage footprints..." -ForegroundColor Gray
$TargetPaths = @("C:\RawrXD", "C:\Windows\Temp\h.ps1", "C:\Windows\Temp\h2.ps1")
foreach ($Path in $TargetPaths) {
    if (Test-Path $Path) {
        Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  -> Purged: $Path" -ForegroundColor DarkGray
    }
}

Write-Host "`n[TEARDOWN] System decommissioned. Baseline compliance restored." -ForegroundColor Green