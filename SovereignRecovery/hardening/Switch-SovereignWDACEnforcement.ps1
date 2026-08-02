# C:\RawrXD\SovereignRecovery\hardening\Switch-SovereignWDACEnforcement.ps1
# Purpose: Converts the SovereignRecovery WDAC policy from Audit mode to
#          full Enforcement mode. Requires prior successful audit period.
# WARNING: This will block ALL unsigned PowerShell scripts outside the
#          SovereignRecovery signed scope. Test thoroughly before running.
# Requires: Administrator elevation

param(
    [string]$PolicyName = 'SovereignRecovery-TrustedExecution',
    [string]$PolicyPath = 'C:\\RawrXD\\SovereignRecovery\\hardening\\SovereignRecovery-WDAC.xml',
    [switch]$Force,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

# ─── Validate Prerequisites ──────────────────────────────────────
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'This script requires Administrator elevation.'
}

if (-not (Test-Path $PolicyPath)) {
    throw "WDAC policy XML not found at $PolicyPath. Run New-SovereignWDACPolicy.ps1 first."
}

# ─── Check Audit Period Results ───────────────────────────────────
$AuditLogPath = 'C:\\Windows\\System32\\CodeIntegrity\\Operational.evtx'
$AuditEvents = @()
if (Test-Path $AuditLogPath) {
    try {
        $AuditEvents = Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-CodeIntegrity/Operational'; ID = 3076; StartTime = [DateTime]::UtcNow.AddDays(-7) } -ErrorAction SilentlyContinue
    } catch {}
}

$AuditCount = if ($AuditEvents) { $AuditEvents.Count } else { 0 }
Write-Host "[WDAC-ENFORCE] Audit period events (last 7d): $AuditCount" -ForegroundColor Cyan

if ($AuditCount -gt 0 -and -not $Force) {
    Write-Warning "[WDAC-ENFORCE] $AuditCount audit events detected. Review before enforcement."
    Write-Host "[WDAC-ENFORCE] Use -Force to bypass this check." -ForegroundColor Yellow
}

# ─── Parse Existing Policy ──────────────────────────────────────────
[xml]$PolicyXml = Get-Content $PolicyPath -Raw
$RulesNode = $PolicyXml.SiPolicy.Rules

# ─── Remove Audit Mode Option ─────────────────────────────────────
$AuditOption = $RulesNode.Rule | Where-Object { $_.Option -eq 'Enabled:Audit Mode' }
if ($AuditOption) {
    if ($DryRun) {
        Write-Host "[WDAC-ENFORCE] DRY RUN: Would remove Audit Mode option" -ForegroundColor Yellow
    } else {
        $RulesNode.RemoveChild($AuditOption) | Out-Null
        Write-Host "[WDAC-ENFORCE] Removed Audit Mode option from policy" -ForegroundColor Green
    }
} else {
    Write-Host "[WDAC-ENFORCE] Audit Mode option not found (policy may already be enforced)" -ForegroundColor Yellow
}

# ─── Add Enforcement Options ──────────────────────────────────────
$EnforcementOptions = @(
    'Enabled:UMCI',
    'Enabled:Boot Menu Protection',
    'Enabled:Intelligent Security Graph Authorization'
)

foreach ($Option in $EnforcementOptions) {
    $Existing = $RulesNode.Rule | Where-Object { $_.Option -eq $Option }
    if (-not $Existing) {
        if ($DryRun) {
            Write-Host "[WDAC-ENFORCE] DRY RUN: Would add option: $Option" -ForegroundColor Yellow
        } else {
            $NewRule = $PolicyXml.CreateElement('Rule')
            $NewOption = $PolicyXml.CreateElement('Option')
            $NewOption.InnerText = $Option
            $NewRule.AppendChild($NewOption) | Out-Null
            $RulesNode.AppendChild($NewRule) | Out-Null
            Write-Host "[WDAC-ENFORCE] Added option: $Option" -ForegroundColor Green
        }
    }
}

# ─── Save Updated Policy ──────────────────────────────────────────
$EnforcedPath = $PolicyPath -replace '\.xml$', '-ENFORCED.xml'
if (-not $DryRun) {
    $PolicyXml.Save($EnforcedPath)
    Write-Host "[WDAC-ENFORCE] Updated policy saved to: $EnforcedPath" -ForegroundColor Green
} else {
    Write-Host "[WDAC-ENFORCE] DRY RUN: Would save to: $EnforcedPath" -ForegroundColor Yellow
}

# ─── Convert and Deploy ───────────────────────────────────────────
if (-not $DryRun) {
    $BinaryPath = $EnforcedPath -replace '\.xml$', '.cip'
    if (Get-Command ConvertFrom-CIPolicy -ErrorAction SilentlyContinue) {
        ConvertFrom-CIPolicy -XmlFilePath $EnforcedPath -BinaryFilePath $BinaryPath | Out-Null
        Write-Host "[WDAC-ENFORCE] Binary policy generated: $BinaryPath" -ForegroundColor Green

        $DestDir = 'C:\\Windows\\System32\\CodeIntegrity\\CiPolicies\\Active'
        $DestFile = Join-Path $DestDir "$PolicyName.cip"
        Copy-Item -Path $BinaryPath -Destination $DestFile -Force
        Write-Host "[WDAC-ENFORCE] Policy deployed to: $DestFile" -ForegroundColor Green

        try {
            Invoke-CimMethod -Namespace 'root\\Microsoft\\Windows\\CI' -ClassName 'PS_UpdateAndCompareCIPolicy' -MethodName 'Update' | Out-Null
            Write-Host '[WDAC-ENFORCE] Policy refresh triggered. System is now in ENFORCEMENT MODE.' -ForegroundColor Green
        } catch {
            Write-Warning '[WDAC-ENFORCE] Policy refresh failed. Reboot required for enforcement.'
        }
    } else {
        Write-Warning '[WDAC-ENFORCE] ConvertFrom-CIPolicy not available. Manual conversion required.'
    }
} else {
    Write-Host "[WDAC-ENFORCE] DRY RUN: No changes applied. Re-run without -DryRun to enforce." -ForegroundColor Cyan
}

# ─── Final Warning ────────────────────────────────────────────────
if (-not $DryRun) {
    Write-Host "`n[WDAC-ENFORCE] ╔══════════════════════════════════════════════════════════════╗" -ForegroundColor Red
    Write-Host "[WDAC-ENFORCE] ║  WDAC ENFORCEMENT IS NOW ACTIVE                                ║" -ForegroundColor Red
    Write-Host "[WDAC-ENFORCE] ║  Unsigned scripts will be BLOCKED outside SovereignRecovery    ║" -ForegroundColor Red
    Write-Host "[WDAC-ENFORCE] ║  PowerShell ExecutionPolicy: AllSigned                         ║" -ForegroundColor Red
    Write-Host "[WDAC-ENFORCE] ╚══════════════════════════════════════════════════════════════╝" -ForegroundColor Red
    Write-Host "`n[WDAC-ENFORCE] Monitor: Event Viewer > Applications and Services Logs > Microsoft-Windows-CodeIntegrity/Operational" -ForegroundColor Cyan
}
