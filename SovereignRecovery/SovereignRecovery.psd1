# ==============================================================================
# SECTION 24: SOVEREIGN MODULE MANIFEST
# ==============================================================================
@{
    RootModule = 'SovereignRecovery.psm1'
    ModuleVersion = '8.1.5'
    GUID = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890'
    Author = 'RAWRXD Architecture Group'
    CompanyName = 'RawrXD Securities'
    Copyright = '(c) 2026 RawrXD Securities. All rights reserved.'
    Description = 'Integrated Telemetry Healing and Unmanaged Automated Hotpatch Backup Archiver System Framework'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Get-TelemetryCleanString',
        'Process-FlashStackResolution',
        'Invoke-EnginePerformanceCertifier',
        'Invoke-FlushRecoveryMatrix',
        'Optimize-BackupStorage',
        'Start-TelemetryDirectoryWatcher',
        'Get-SovereignConfig',
        'Stop-SovereignEngine',
        'Get-SovereignHealthReport',
        'Test-SovereignSecurityGate',
        'Start-SovereignSwarmWatcher',
        'Start-SovereignSwarmWatcherNonBlocking',
        'Invoke-SovereignLocalHealer',
        'Get-SovereignClusterSkew'
    )
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    FileList = @(
        'SovereignRecovery.psm1',
        'harness.ps1',
        'SovereignOrchestrator.ps1',
        'SovereignOneClick.ps1',
        'SovereignServerBackend.ps1',
        'LocalSwarmSimulator.ps1',
        'SwarmAggregator.ps1',
        'SwarmLogRotator.ps1',
        'SovereignTeardown.ps1',
        'SovereignReportBuilder.ps1',
        'SovereignLocalHealer.ps1',
        'SovereignClusterSkew.ps1',
        'SovereignTaskInstaller.ps1',
        'SovereignApiValidator.ps1',
        'SwarmLoadTest.ps1',
        'SwarmProfiler.ps1',
        'SwarmMonitor.ps1',
        'SovereignSiemBridge.ps1',
        'SovereignEventLog.ps1',
        'SovereignLogQuery.ps1',
        'SovereignController.ps1',
        'SovereignSwarmWatcher.ps1',
        'SovereignNonBlockingWatcher.ps1'
    )
    PrivateData = @{
        PSData = @{
            Tags = @('Recovery','Hotpatch','Telemetry','Self-Healing','Swarm','Zero-Dependency')
            LicenseUri = ''
            ProjectUri = ''
            IconUri = ''
            ReleaseNotes = 'v8.1.5: Thread-safe HttpListener, non-blocking swarm watchers, AST-based local healer.'
        }
    }
}