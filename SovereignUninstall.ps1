Write-Host "`n[UNINSTALL] Removing Sovereign Scheduled Task..." -ForegroundColor Yellow

$TaskName = "SovereignRuntimeOrchestrator"

try {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop
        Write-Host "[SUCCESS] Scheduled task '$TaskName' removed." -ForegroundColor Green
    } else {
        Write-Host "[UNINSTALL] Task not found. Already clean." -ForegroundColor DarkGray
    }
} catch {
    Write-Warning "Administrative elevation required to remove scheduled tasks."
}

# Clean PSModulePath
$CurrentPaths = [Environment]::GetEnvironmentVariable("PSModulePath", "User")
if ($CurrentPaths) {
    $Cleaned = ($CurrentPaths -split ";" | Where-Object { $_ -ne "C:\RawrXD" -and $_ -ne "" }) -join ";"
    [Environment]::SetEnvironmentVariable("PSModulePath", $Cleaned, "User")
    Write-Host "[UNINSTALL] Cleaned PSModulePath." -ForegroundColor Green
}