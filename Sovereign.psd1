#
# Module manifest for module 'Sovereign'
#
# Generated on: 2026-08-01
#

@{
    RootModule = 'Sovereign.psm1'
    ModuleVersion = '1.0.0'
    GUID = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890'
    Author = 'Sovereign Systems'
    CompanyName = 'Sovereign Systems'
    Copyright = '(c) 2026 Sovereign Systems. All rights reserved.'
    Description = 'Zero-dependency self-healing automation runtime with AST-driven security gate, isolated sandbox execution, and multi-node swarm telemetry.'
    PowerShellVersion = '5.1'
    DotNetFrameworkVersion = '4.6.1'
    RequiredModules = @()
    FunctionsToExport = @(
        'Invoke-SovereignRecovery'
        'Invoke-SovereignRollback'
        'Invoke-TelemetryStream'
        'Start-ContinuousStreamProcessor'
        'Get-ClusterMetrics'
        'Write-MetricPoint'
        'Get-MetricsHistory'
        'Test-SovereignSecurityGate'
    )
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    PrivateData = @{
        PSData = @{
            Tags = @('Automation', 'Security', 'AST', 'Healing', 'Swarm', 'Telemetry')
            LicenseUri = ''
            ProjectUri = ''
            ReleaseNotes = 'Initial release: Sovereign Engine with RunspacePool isolation, AST security gate, and swarm node agents.'
        }
    }
}
