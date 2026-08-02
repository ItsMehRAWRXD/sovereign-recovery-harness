#Requires -Version 5.1
# Sovereign.psm1 — Root module loader for the Sovereign Recovery Framework
$Script:SovereignRoot = Split-Path $PSScriptRoot -Parent
if (-not $Script:SovereignRoot) { $Script:SovereignRoot = $PSScriptRoot }

$Components = @(
    "SovereignEngine.ps1"
    "SovereignConfig.ps1"
    "SovereignController.ps1"
    "SovereignMonitor.ps1"
    "SovereignSecurityGate.ps1"
    "SovereignHealthReport.ps1"
    "SovereignServerBackend.ps1"
    "SovereignNodeAgent.ps1"
    "SovereignOneClick.ps1"
    "SovereignInstall.ps1"
    "SovereignTeardown.ps1"
    "SovereignUninstall.ps1"
    "SovereignProfiler.ps1"
    "SovereignIntegrityScan.ps1"
    "SovereignSkewAnalyzer.ps1"
    "SovereignCompaction.ps1"
    "SovereignFinalize.ps1"
    "SovereignStressTest.ps1"
    "SwarmAggregator.ps1"
    "SwarmLogRotator.ps1"
    "LocalSwarmSimulator.ps1"
)

foreach ($file in $Components) {
    $fullPath = Join-Path $Script:SovereignRoot $file
    if (Test-Path $fullPath) {
        try { . $fullPath } catch { Write-Warning "Failed to load $file : $_" }
    }
}

$RecoveryComponents = @(
    "SovereignRecovery\SovereignRecoveryManager.ps1"
    "SovereignRecovery\SovereignStreamProcessor.ps1"
    "SovereignRecovery\SovereignMetricsCollector.ps1"
    "SovereignRecovery\SovereignDashboard.ps1"
    "SovereignRecovery\SovereignAlertEngine.ps1"
    "SovereignRecovery\SovereignHeartbeat.ps1"
    "SovereignRecovery\SovereignBackupVerifier.ps1"
)

foreach ($file in $RecoveryComponents) {
    $fullPath = Join-Path $Script:SovereignRoot $file
    if (Test-Path $fullPath) {
        try { . $fullPath } catch { Write-Warning "Failed to load $file : $_" }
    }
}

Export-ModuleMember -Function @(
    "Invoke-SovereignRecovery"
    "Invoke-SovereignRollback"
    "Invoke-TelemetryStream"
    "Start-ContinuousStreamProcessor"
    "Get-ClusterMetrics"
    "Write-MetricPoint"
    "Get-MetricsHistory"
    "Test-SovereignSecurityGate"
)
