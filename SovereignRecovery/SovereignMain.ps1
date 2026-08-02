#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Main - Unified entry point for the entire framework.
.DESCRIPTION
    Parses command-line arguments and delegates to the appropriate
    module. Provides a single command to manage all operations.
#>
param(
    [Parameter(Position=0)]
    [ValidateSet('init','start','stop','status','backup','health','dashboard','alert','repair','test','migrate','report','update','update-apply','update-daemon','update-config','update-status','update-reset','help')]
    [string]$Action = 'help',
    [Parameter(ValueFromRemainingArguments=$true)]
    [string[]]$ExtraArgs
)

$BaseDir = 'C:\RawrXD\SovereignRecovery'
$ErrorActionPreference = 'Stop'

function Show-Banner {
    Write-Host @"
   _____                  __                                
  / ___/____  ___  ____  / /_____  ____  ____  ____  __  __
  \__ \/ __ \/ _ \/ __ \/ __/ __ \/ __ \/ __ \/ _ \/ / / /
 ___/ / /_/ /  __/ / / / /_/ /_/ / /_/ / / / /  __/ /_/ / 
/____/ .___/\___/_/ /_/\__/\____/____/_/ /_/\___/\__, /  
    /_/                                        /____/     
"@ -ForegroundColor Green
    Write-Host "Sovereign Recovery Harness v2.0`n" -ForegroundColor Cyan
}
function Invoke-Init {
    Write-Host "[MAIN] Initializing framework..."
    & "$BaseDir\SovereignBootstrapper.ps1" -BaseDir $BaseDir
}
function Invoke-Start {
    Write-Host "[MAIN] Starting all services..."
    & "$BaseDir\SovereignBootstrapper.ps1" -BaseDir $BaseDir
}
function Invoke-Stop {
    Write-Host "[MAIN] Stopping all services..."
    $services = @('SovereignServerBackend','SovereignStreamProcessor','SovereignHeartbeat','SovereignAlertEngine','SovereignProcessGuardian','SovereignWatchdog','SovereignAutoScaler')
    foreach ($s in $services) {
        Get-Process | Where-Object { $_.ProcessName -like "*$s*" } | ForEach-Object {
            Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
            Write-Host "  Stopped $($_.ProcessName)"
        }
    }
}
function Invoke-Status {
    Write-Host "[MAIN] Service Status:`n"
    & "$BaseDir\SovereignCli.ps1" -Command status
}
function Invoke-Backup {
    Write-Host "[MAIN] Running backup..."
    & "$BaseDir\SovereignBackupEngine.ps1"
}
function Invoke-Health {
    Write-Host "[MAIN] Running health check..."
    & "$BaseDir\SovereignHealthCheck.ps1" -Fix
}
function Invoke-Dashboard {
    Write-Host "[MAIN] Launching dashboard..."
    Start-Process 'http://localhost:8080'
}
function Invoke-Alert {
    Write-Host "[MAIN] Triggering alert engine..."
    & "$BaseDir\SovereignAlertEngine.ps1"
}
function Invoke-Repair {
    Write-Host "[MAIN] Running local healer..."
    & "$BaseDir\SovereignLocalHealer.ps1"
}
function Invoke-Test {
    Write-Host "[MAIN] Running test harness..."
    & "$BaseDir\SovereignTestHarness.ps1"
}
function Invoke-Migrate {
    Write-Host "[MAIN] Running migrations..."
    & "$BaseDir\SovereignMigrationEngine.ps1"
}
function Invoke-Report {
    Write-Host "[MAIN] Generating report..."
    & "$BaseDir\SovereignReportGenerator.ps1"
}
function Show-Help {
    Show-Banner
    Write-Host @"
Usage: .\SovereignMain.ps1 <Action> [options]

Actions:
  init      - Initialize framework directories and configs
  start     - Start all background services
  stop      - Stop all background services
  status    - Show running service status
  backup    - Run incremental backup
  health    - Run health checks with auto-fix
  dashboard - Open web dashboard
  alert     - Trigger alert engine scan
  repair    - Run AST-based code repair
  test      - Run test harness
  migrate   - Run pending migrations
  report    - Generate HTML report
  update    - Check for updates
  update-apply - Apply pending updates
  update-daemon - Start background update daemon
  help      - Show this help

Examples:
  .\SovereignMain.ps1 start
  .\SovereignMain.ps1 health
  .\SovereignMain.ps1 status
  .\SovereignMain.ps1 update
  .\SovereignMain.ps1 update-apply
"@
}

Show-Banner
switch ($Action) {
    'init'      { Invoke-Init }
    'start'     { Invoke-Start }
    'stop'      { Invoke-Stop }
    'status'    { Invoke-Status }
    'backup'    { Invoke-Backup }
    'health'    { Invoke-Health }
    'dashboard' { Invoke-Dashboard }
    'alert'     { Invoke-Alert }
    'repair'    { Invoke-Repair }
    'test'      { Invoke-Test }
    'migrate'   { Invoke-Migrate }
    'report'    { Invoke-Report }
    'update'    { & "$BaseDir\SovereignSelfUpdater.ps1" -CheckOnly }
    'update-apply' { & "$BaseDir\SovereignSelfUpdater.ps1" }
    'update-daemon' { Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignSelfUpdater.ps1",'-Daemon' -WindowStyle Hidden }
    'help'      { Show-Help }
}
