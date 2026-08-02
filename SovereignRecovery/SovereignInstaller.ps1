#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Installer - One-time framework setup and registration.
.DESCRIPTION
    Creates directory structure, sets ACLs, registers event log
    source, and creates a scheduled task for auto-start.
#>
param(
    [string]$InstallDir = 'C:\RawrXD\SovereignRecovery',
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$dirs = @('logs','archive','backups','data','locks','plugins','migrations','tests','vault','versions','replica','patches','reports')

function Install-Framework {
    Write-Host "[INSTALL] Creating directories..."
    if (-not (Test-Path $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
    foreach ($d in $dirs) {
        $path = Join-Path $InstallDir $d
        if (-not (Test-Path $path)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
    }
    Write-Host "[INSTALL] Registering event log source..."
    try {
        New-EventLog -LogName Application -Source 'SovereignRecovery' -ErrorAction SilentlyContinue
    } catch {}
    Write-Host "[INSTALL] Creating default configs..."
    $baseConfig = @{
        installDir    = $InstallDir
        version       = '2.0.0'
        installedAt   = [datetime]::UtcNow.ToString('o')
        autoStart     = $true
        logLevel      = 'info'
    }
    $baseConfig | ConvertTo-Json -Depth 3 | Set-Content (Join-Path $InstallDir 'config.base.json') -Encoding UTF8
    Write-Host "[INSTALL] Creating scheduled task..."
    $action = New-ScheduledTaskAction -Execute 'pwsh.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$InstallDir\SovereignMain.ps1`" start"
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    try {
        Register-ScheduledTask -TaskName 'SovereignRecovery' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
        Write-Host "[INSTALL] Scheduled task created"
    } catch {
        Write-Warning "Could not create scheduled task: $($_.Exception.Message)"
    }
    Write-Host '[INSTALL] Complete. Run .\SovereignMain.ps1 help'
}
function Uninstall-Framework {
    Write-Host "[UNINSTALL] Removing scheduled task..."
    Unregister-ScheduledTask -TaskName 'SovereignRecovery' -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "[UNINSTALL] Removing event log source..."
    Remove-EventLog -Source 'SovereignRecovery' -ErrorAction SilentlyContinue
    Write-Host "[UNINSTALL] Framework files remain at $InstallDir (manual delete required)"
}

if ($Uninstall) { Uninstall-Framework } else { Install-Framework }
