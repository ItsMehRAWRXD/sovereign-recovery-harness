# ==============================================================================
# SOVEREIGN RECOVERY MODULE - AGGREGATE FUNCTION LOADER
# ==============================================================================
# Dot-source all component scripts to aggregate functions into the module scope

$ModuleRoot = $PSScriptRoot

$ComponentScripts = @(
    'harness.ps1'
    'SovereignOrchestrator.ps1'
    'SovereignLocalHealer.ps1'
    'SovereignSwarmWatcher.ps1'
    'SovereignNonBlockingWatcher.ps1'
    'SovereignClusterSkew.ps1'
    'SwarmAggregator.ps1'
    'SwarmLogRotator.ps1'
    'SovereignReportBuilder.ps1'
    'SovereignSiemBridge.ps1'
    'SovereignEventLog.ps1'
    'SovereignLogQuery.ps1'
    'SovereignApiValidator.ps1'
    'SovereignTaskInstaller.ps1'
    'SwarmLoadTest.ps1'
    'SwarmProfiler.ps1'
    'SwarmMonitor.ps1'
    'SovereignController.ps1'
    'SovereignTeardown.ps1'
)

foreach ($Script in $ComponentScripts) {
    $ScriptPath = Join-Path $ModuleRoot $Script
    if (Test-Path $ScriptPath) {
        . $ScriptPath
    }
}

Export-ModuleMember -Function @(
    'Get-TelemetryCleanString'
    'Process-FlashStackResolution'
    'Invoke-EnginePerformanceCertifier'
    'Invoke-FlushRecoveryMatrix'
    'Optimize-BackupStorage'
    'Start-TelemetryDirectoryWatcher'
    'Get-SovereignConfig'
    'Stop-SovereignEngine'
    'Get-SovereignHealthReport'
    'Test-SovereignSecurityGate'
    'Start-SovereignSwarmWatcher'
    'Start-SovereignSwarmWatcherNonBlocking'
    'Invoke-SovereignLocalHealer'
    'Get-SovereignClusterSkew'
)