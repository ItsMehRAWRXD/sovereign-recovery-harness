#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign One-Click - Single-command full framework deployment.
.DESCRIPTION
    Combines installer, bootstrapper, and dashboard launcher
    into one command. Use this to stand up the entire system.
#>
param(
    [switch]$Force,
    [switch]$NoDashboard
)

$BaseDir = 'C:\RawrXD\SovereignRecovery'
$ErrorActionPreference = 'Stop'

Write-Host @"
   _____                  __                                
  / ___/____  ___  ____  / /_____  ____  ____  ____  __  __
  \__ \/ __ \/ _ \/ __ \/ __/ __ \/ __ \/ __ \/ _ \/ / / /
 ___/ / /_/ /  __/ / / / /_/ /_/ / /_/ / / / /  __/ /_/ / 
/____/ .___/\___/_/ /_/\__/\____/____/_/ /_/\___/\__, /  
    /_/                                        /____/     
"@ -ForegroundColor Green
Write-Host "Sovereign Recovery Harness - One-Click Deploy`n" -ForegroundColor Cyan

if (-not (Test-Path $BaseDir) -or $Force) {
    Write-Host "[ONECLICK] Running installer..."
    & "$BaseDir\SovereignInstaller.ps1" -InstallDir $BaseDir
}

Write-Host "[ONECLICK] Starting services..."
& "$BaseDir\SovereignMain.ps1" start

Write-Host "[ONECLICK] Running health check..."
& "$BaseDir\SovereignHealthCheck.ps1" -Fix

if (-not $NoDashboard) {
    Write-Host "[ONECLICK] Launching dashboard..."
    Start-Sleep -Seconds 3
    Start-Process 'http://localhost:8080'
}

Write-Host "`n[ONECLICK] Deployment complete!" -ForegroundColor Green
Write-Host "Dashboard: http://localhost:8080"
Write-Host "Metrics:   http://localhost:9090/metrics"
Write-Host "API:       http://localhost:8080/api/status"
Write-Host "CLI:       .\SovereignMain.ps1 help"
