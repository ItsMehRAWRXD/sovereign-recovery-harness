# C:\RawrXD\SovereignRecovery\hardening\Register-SovereignSyntheticAuditCI.ps1
# Purpose: Registers the synthetic audit as a continuous integration task
#          with daily execution, webhook/email reporting, and failure alerting.
# Requires: Administrator elevation (for Task Scheduler registration)

param(
    [string]$TaskName = 'SovereignRecovery-SyntheticAudit-CI',
    [string]$AuditScript = 'C:\\RawrXD\\SovereignRecovery\\hardening\\Invoke-SovereignSyntheticAudit.ps1',
    [string]$ReportDir = 'C:\\RawrXD\\SovereignRecovery\\hardening\\ci-reports',
    [string]$WebhookUrl = '',
    [string]$SmtpServer = '',
    [string]$SmtpFrom = 'sovereign@rawrxd.local',
    [string]$SmtpTo = '',
    [string]$Schedule = 'Daily',  # Daily, Hourly, Weekly
    [string]$Time = '02:00',
    [switch]$Register,
    [switch]$RunNow
)

$ErrorActionPreference = 'Stop'

# ─── Ensure Directories ───────────────────────────────────────────
if (-not (Test-Path $ReportDir)) {
    New-Item -ItemType Directory -Path $ReportDir -Force | Out-Null
}

# ─── Build CI Wrapper Script ──────────────────────────────────────
$WrapperPath = Join-Path $ReportDir 'ci-runner.ps1'
$WrapperContent = @"
# Auto-generated CI runner for SovereignRecovery Synthetic Audit
# Generated: $([DateTime]::UtcNow.ToString('o'))

param([string]`$WebhookUrl = '$WebhookUrl',
      [string]`$SmtpServer = '$SmtpServer',
      [string]`$SmtpFrom = '$SmtpFrom',
      [string]`$SmtpTo = '$SmtpTo')

`$ReportPath = '$ReportDir\audit_`$(Get-Date -Format yyyyMMdd_HHmmss).json'
`$LogPath = '$ReportDir\audit_`$(Get-Date -Format yyyyMMdd_HHmmss).log'

function Write-CiLog([string]`$Message) {
    `$Line = "[`$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] `$Message"
    Write-Host `$Line
    `$Line | Add-Content `$LogPath -Encoding UTF8
}

Write-CiLog 'Starting SovereignRecovery synthetic audit CI run...'

try {
    . '$AuditScript' -VerboseOutput
    `$ExitCode = `$LASTEXITCODE
    Write-CiLog "Audit completed with exit code: `$ExitCode"

    if (Test-Path '$ReportDir\..\synthetic_audit_report.json') {
        Copy-Item '$ReportDir\..\synthetic_audit_report.json' `$ReportPath -Force
        Write-CiLog "Report copied to: `$ReportPath"
    }

    if (`$ExitCode -ne 0) {
        Write-CiLog 'AUDIT FAILURE DETECTED — initiating alert pipeline'

        # Webhook notification
        if (`$WebhookUrl) {
            try {
                `$Body = @{ text = "SovereignRecovery Synthetic Audit FAILED at `$(`$env:COMPUTERNAME). Review: `$ReportPath" } | ConvertTo-Json -Compress
                Invoke-RestMethod -Uri `$WebhookUrl -Method POST -Body `$Body -ContentType 'application/json' -TimeoutSec 30
                Write-CiLog 'Webhook alert sent'
            } catch {
                Write-CiLog "Webhook failed: `$(`$_.Exception.Message)"
            }
        }

        # Email notification
        if (`$SmtpServer -and `$SmtpTo) {
            try {
                `$Subject = "[ALERT] SovereignRecovery Audit Failure — `$(`$env:COMPUTERNAME)"
                `$Body = "Synthetic audit failed on `$(`$env:COMPUTERNAME) at `$(Get-Date).`n`nReport: `$ReportPath`n`nLog: `$LogPath"
                Send-MailMessage -SmtpServer `$SmtpServer -From `$SmtpFrom -To `$SmtpTo -Subject `$Subject -Body `$Body -Attachments `$ReportPath -ErrorAction Stop
                Write-CiLog 'Email alert sent'
            } catch {
                Write-CiLog "Email failed: `$(`$_.Exception.Message)"
            }
        }
    } else {
        Write-CiLog 'All synthetic audit tests passed successfully.'
    }
} catch {
    Write-CiLog "CRITICAL ERROR in CI runner: `$(`$_.Exception.Message)"
    exit 1
}

Write-CiLog 'CI run complete.'
"@

$WrapperContent | Set-Content $WrapperPath -Encoding UTF8 -Force
Write-Host "[CI] Wrapper script generated: $WrapperPath" -ForegroundColor Green

# ─── Register Scheduled Task ──────────────────────────────────────
if ($Register) {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Warning '[CI] Task registration requires Administrator elevation.'
    }

    $Action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -File `"$WrapperPath`""

    $Trigger = switch ($Schedule) {
        'Hourly'  { New-ScheduledTaskTrigger -Once -At $Time -RepetitionInterval (New-TimeSpan -Hours 1) -RepetitionDuration (New-TimeSpan -Days 1) }
        'Weekly'  { New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At $Time }
        default   { New-ScheduledTaskTrigger -Daily -At $Time }
    }

    $Principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -WakeToRun

    try {
        $Existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($Existing) { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue }
        Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings -Force | Out-Null
        Write-Host "[CI] Scheduled task registered: $TaskName ($Schedule at $Time)" -ForegroundColor Green
    } catch {
        Write-Warning "[CI] Failed to register task: $($_.Exception.Message)"
    }
}

# ─── Execute Now ──────────────────────────────────────────────────
if ($RunNow) {
    Write-Host "[CI] Executing synthetic audit now..." -ForegroundColor Cyan
    & $WrapperPath
}

# ─── Summary ──────────────────────────────────────────────────────
Write-Host "`n[CI] SovereignRecovery Synthetic Audit CI Configuration" -ForegroundColor Cyan
Write-Host "  Task Name:    $TaskName" -ForegroundColor White
Write-Host "  Schedule:     $Schedule at $Time" -ForegroundColor White
Write-Host "  Audit Script: $AuditScript" -ForegroundColor White
Write-Host "  Report Dir:   $ReportDir" -ForegroundColor White
Write-Host "  Webhook:      $(if ($WebhookUrl) { $WebhookUrl } else { 'Not configured' })" -ForegroundColor White
Write-Host "  SMTP:         $(if ($SmtpServer) { $SmtpServer } else { 'Not configured' })" -ForegroundColor White
Write-Host "`n[CI] To register: re-run with -Register switch" -ForegroundColor Yellow
Write-Host "[CI] To run now:   re-run with -RunNow switch" -ForegroundColor Yellow
