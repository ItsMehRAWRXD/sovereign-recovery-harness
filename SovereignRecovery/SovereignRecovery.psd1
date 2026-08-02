@{
    RootModule = 'SovereignRecovery.psm1'
    ModuleVersion = '2.0.0'
    GUID = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890'
    Author = 'Sovereign'
    CompanyName = 'Sovereign Systems'
    Copyright = '(c) 2026 Sovereign Systems. All rights reserved.'
    Description = 'Zero-dependency Sovereign Recovery Harness for PowerShell 7.6.3'
    PowerShellVersion = '7.0'
    FunctionsToExport = @(
        'Initialize-Harness','Get-DeterministicRandom','Get-RandomBytes','Write-SiemEvent',
        'Read-TelemetryStream','Read-WindowsEventLog','Get-ProcessStack','Get-ProcessMemoryMap',
        'Get-ProcessHandleSummary','Test-PatchCertification','Apply-CertifiedPatch','Restore-PatchBackup',
        'Start-IngestionPipeline','Register-SwarmNode','Invoke-SwarmCommand','Get-SwarmConsensus',
        'Protect-SovereignData','Unprotect-SovereignData','Compress-SovereignPayload','Expand-SovereignPayload',
        'Start-SelfHealingLoop','Update-HealthCache','Get-HealthCache','Set-IntegrityBaseline',
        'Test-IntegrityBaseline','Get-ServiceHealth','Get-RegistrySnapshot','Test-SovereignNetwork',
        'Convert-CronExpression','Invoke-ScheduledTask','Test-TenantIsolation','Get-HarnessStatus',
        'Repair-SovereignScript','Register-Node','Add-OrchestratorTask','Start-OrchestratorLoop',
        'Stop-Orchestrator','Get-OrchestratorState','Measure-ClusterSkew','Test-SkewThreshold',
        'Check-ForUpdates','Invoke-Update','Start-UpdateDaemon','Get-LocalVersion','Get-RemoteManifest'
    )
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    PrivateData = @{
        PSData = @{
            Tags = @('Recovery','Sovereign','Harness','ZeroDependency')
            LicenseUri = ''
            ProjectUri = ''
        }
    }
}
