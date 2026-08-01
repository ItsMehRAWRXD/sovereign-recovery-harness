# ==============================================================================
# SECTION 28: PERSISTENT WINDOWS SCHEDULED TASK SYSTEM INSTALLER
# ==============================================================================
Write-Host "`n[TASK_ENGINE] Provisioning persistent system bootstrapper hook..." -ForegroundColor Cyan

$TaskName = "SovereignRuntimeOrchestrator"
$ScriptTarget = "C:\RawrXD\SovereignRecovery\SovereignOneClick.ps1"

if (-not (Test-Path $ScriptTarget)) {
    Write-Warning "Master orchestrator script missing at $ScriptTarget. Verification pass deferred."
    return
}

try {
    $OldTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($OldTask) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        Write-Host "  [CLEANUP] Removed historical scheduled task registration entries." -ForegroundColor DarkGray
    }

    $TaskAction = New-ScheduledTaskAction -Execute "pwsh.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$ScriptTarget`""
    $TaskTrigger = New-ScheduledTaskTrigger -AtStartup
    $TaskPrincipal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    $TaskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)

    Register-ScheduledTask -TaskName $TaskName -Action $TaskAction -Trigger $TaskTrigger -Principal $TaskPrincipal -Settings $TaskSettings | Out-Null

    Write-Host "[SUCCESS] Sovereign Engine successfully bound to the Windows Task Scheduler." -ForegroundColor Green
    Write-Host "  -> Task Namespace : $TaskName" -ForegroundColor Gray
    Write-Host "  -> Execution Mode  : At Startup (NT AUTHORITY\SYSTEM)" -ForegroundColor Gray
}
catch {
    Write-Warning "Administrative elevation is required to write or modify Windows Scheduled Tasks."
    Write-Host "  [TASK_FALLBACK] Emulating registration footprint outputs inside workspace stream instead:" -ForegroundColor DarkGray
    Write-Host "  [MOCK_REGISTRATION] Register-ScheduledTask -TaskName $TaskName -Trigger AtStartup -User SYSTEM" -ForegroundColor Gray
}