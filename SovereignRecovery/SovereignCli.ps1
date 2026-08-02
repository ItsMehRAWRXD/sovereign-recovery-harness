#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign CLI - Interactive command-line interface for the framework.
.DESCRIPTION
    Provides commands to start/stop services, view status, trigger
    backups, run health checks, and manage the recovery harness.
#>
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('status','start','stop','restart','backup','health','logs','dashboard','update','update-apply','help')]
    [string]$Command,
    [string[]]$Args
)

$BaseDir = 'C:\RawrXD\SovereignRecovery'
$services = @('SovereignServerBackend','SovereignStreamProcessor','SovereignHeartbeat','SovereignAlertEngine','SovereignProcessGuardian','SovereignWatchdog')

function Get-ServiceStatus {
    foreach ($s in $services) {
        $proc = Get-Process | Where-Object { $_.ProcessName -like "*$s*" } | Select-Object -First 1
        $status = if ($proc) { 'RUNNING PID=' + $proc.Id } else { 'STOPPED' }
        Write-Host ('{0,-30} {1}' -f $s,$status)
    }
}
function Start-Services {
    foreach ($s in $services) {
        $path = Join-Path $BaseDir "$s.ps1"
        if (Test-Path $path) {
            Start-Process pwsh -ArgumentList '-NoProfile','-File',$path -WindowStyle Hidden
            Write-Host "Started $s"
        }
    }
}
function Stop-Services {
    foreach ($s in $services) {
        Get-Process | Where-Object { $_.ProcessName -like "*$s*" } | ForEach-Object {
            Stop-Process -Id $_.Id -Force
            Write-Host "Stopped $($_.ProcessName)"
        }
    }
}
function Show-Logs {
    $log = Join-Path $BaseDir 'logs\SovereignRecovery.log'
    if (Test-Path $log) { Get-Content $log -Tail 50 } else { Write-Host "No log file found" }
}
function Show-Help {
    Write-Host @"
Sovereign Recovery Harness CLI
Commands:
  status    - Show service status
  start     - Start all services
  stop      - Stop all services
  restart   - Stop then start all services
  backup    - Run backup engine
  health    - Run health check
  logs      - Show recent logs
  dashboard - Open dashboard URL
  update    - Check for updates
  update-apply - Apply pending updates
  help      - Show this help
"@
}

switch ($Command) {
    'status'    { Get-ServiceStatus }
    'start'     { Start-Services }
    'stop'      { Stop-Services }
    'restart'   { Stop-Services; Start-Sleep 2; Start-Services }
    'backup'    { & "$BaseDir\SovereignBackupEngine.ps1" }
    'health'    { & "$BaseDir\SovereignHealthCheck.ps1" }
    'logs'      { Show-Logs }
    'dashboard' { Start-Process 'http://localhost:8080' }
    'update'    { & "$BaseDir\SovereignSelfUpdater.ps1" -CheckOnly }
    'update-apply' { & "$BaseDir\SovereignSelfUpdater.ps1" }
    'help'      { Show-Help }
}
