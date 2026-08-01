Write-Host "`n[INSTALL] Registering Sovereign Scheduled Task..." -ForegroundColor Cyan

$TaskName = "SovereignRuntimeOrchestrator"
$ScriptTarget = "C:\RawrXD\SovereignOneClick.ps1"

if (-not (Test-Path $ScriptTarget)) {
    Write-Warning "Master orchestrator missing at $ScriptTarget"
    return
}

try {
    $OldTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($OldTask) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        Write-Host "  [CLEANUP] Removed old task registration." -ForegroundColor DarkGray
    }

    $Action = New-ScheduledTaskAction -Execute "pwsh.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$ScriptTarget`""
    $Trigger = New-ScheduledTaskTrigger -AtStartup
    $Principal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    $Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)

    Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings | Out-Null

    Write-Host "[SUCCESS] Sovereign Engine bound to Windows Task Scheduler." -ForegroundColor Green
    Write-Host "  -> Task: $TaskName" -ForegroundColor Gray
    Write-Host "  -> Mode: At Startup (NT AUTHORITY\SYSTEM)" -ForegroundColor Gray
} catch {
    Write-Warning "Administrative elevation required."
    Write-Host "  [FALLBACK] Emulating registration:" -ForegroundColor DarkGray
    Write-Host "  Register-ScheduledTask -TaskName $TaskName -Trigger AtStartup -User SYSTEM" -ForegroundColor Gray
}