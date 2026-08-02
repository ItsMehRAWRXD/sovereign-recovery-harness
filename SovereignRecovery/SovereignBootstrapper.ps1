#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Bootstrapper - One-shot system initialization and startup.
.DESCRIPTION
    Orchestrates the startup sequence: health checks, dependency
    resolution, config loading, and daemon spawning in correct order.
#>
param(
    [string]$BaseDir = 'C:\RawrXD\SovereignRecovery',
    [switch]$DryRun
)

$script:startupLog = [System.Collections.Generic.List[string]]::new()
function Log-Step([string]$step,[string]$status,[string]$detail='') {
    $line = "[{0}] [{1}] {2} {3}" -f ([datetime]::UtcNow.ToString('o')),$status,$step,$detail
    $script:startupLog.Add($line)
    Write-Host $line
}
function Invoke-Step([string]$name,[scriptblock]$action,[int]$timeoutSeconds=60) {
    Log-Step $name 'START'
    if ($DryRun) { Log-Step $name 'SKIP' '(dry run)'; return $true }
    try {
        $job = Start-Job -ScriptBlock $action
        if (-not (Wait-Job $job -Timeout $timeoutSeconds)) {
            Stop-Job $job; Remove-Job $job
            throw "Timeout after ${timeoutSeconds}s"
        }
        Receive-Job $job | Out-Null
        Remove-Job $job
        Log-Step $name 'OK'
        return $true
    } catch {
        Log-Step $name 'FAIL' $_.Exception.Message
        return $false
    }
}

$steps = @(
    @{ name='HealthCheck'; action={ & "$BaseDir\SovereignHealthCheck.ps1" -Fix } },
    @{ name='ConfigLoad'; action={ & "$BaseDir\SovereignConfigManager.ps1" } },
    @{ name='DependencyResolve'; action={ & "$BaseDir\SovereignDependencyResolver.ps1" } },
    @{ name='AuditInit'; action={ & "$BaseDir\SovereignAuditTrail.ps1" -Category 'SYSTEM' -Message 'Bootstrap started' } },
    @{ name='ServerBackend'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignServerBackend.ps1" -WindowStyle Hidden } },
    @{ name='StreamProcessor'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignStreamProcessor.ps1" -WindowStyle Hidden } },
    @{ name='Heartbeat'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignHeartbeat.ps1" -WindowStyle Hidden } },
    @{ name='AlertEngine'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignAlertEngine.ps1" -WindowStyle Hidden } },
    @{ name='ProcessGuardian'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignProcessGuardian.ps1" -WindowStyle Hidden } },
    @{ name='Watchdog'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignWatchdog.ps1" -WindowStyle Hidden } },
    @{ name='SelfUpdater'; action={ Start-Process pwsh -ArgumentList '-NoProfile','-File',"$BaseDir\SovereignSelfUpdater.ps1",'-Daemon' -WindowStyle Hidden } }
)

$ok = 0; $fail = 0
foreach ($s in $steps) {
    if (Invoke-Step $s.name $s.action) { $ok++ } else { $fail++ }
}
Log-Step 'BOOTSTRAP' 'DONE' "$ok OK, $fail FAIL"
$script:startupLog | Set-Content "$BaseDir\bootstrap.log" -Encoding UTF8
