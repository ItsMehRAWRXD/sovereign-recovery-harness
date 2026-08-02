# C:\RawrXD\SovereignRecovery\hardening\Deploy-SovereignHardening.ps1
# Purpose: Master deployment script that orchestrates the entire hardening
#          pipeline: code signing, WDAC policy, log rotation, WEF, and synthetic audit.
# Requires: Administrator elevation

param(
    [switch]$SignOnly,
    [switch]$WDACOnly,
    [switch]$LogRotateOnly,
    [switch]$WEFOnly,
    [switch]$AuditOnly,
    [switch]$FullDeploy,
    [string]$CollectorAddress = 'collector.sovereign.local'
)

$ErrorActionPreference = 'Stop'
$StartTime = [DateTime]::UtcNow

function Write-DeployLog {
    param([string]$Level, [string]$Message)
    $Line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
    Write-Host $Line -ForegroundColor $(switch ($Level) { 'INFO' { 'Cyan' } 'SUCCESS' { 'Green' } 'WARN' { 'Yellow' } 'ERROR' { 'Red' } default { 'White' } })
    $Line | Add-Content 'C:\\RawrXD\\SovereignRecovery\\hardening\\deploy.log' -Encoding UTF8 -ErrorAction SilentlyContinue
}

# ─── Validate Elevation ─────────────────────────────────────────────
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'This deployment script requires Administrator elevation.'
}

Write-DeployLog -Level INFO -Message "SovereignRecovery Hardening Deployment Started"
Write-DeployLog -Level INFO -Message "Mode: $(if ($FullDeploy) { 'FULL' } else { 'PARTIAL' })"

# ─── Phase 1: Code Signing ──────────────────────────────────────────
if ($SignOnly -or $FullDeploy) {
    Write-DeployLog -Level INFO -Message 'Phase 1: Code Signing'
    $CertScript = Join-Path $PSScriptRoot 'New-SovereignCodeSigningCert.ps1'
    if (Test-Path $CertScript) {
        & $CertScript
        Write-DeployLog -Level SUCCESS -Message 'Code signing complete'
    } else {
        Write-DeployLog -Level ERROR -Message "Code signing script not found: $CertScript"
    }
}

# ─── Phase 2: WDAC Policy ───────────────────────────────────────────
if ($WDACOnly -or $FullDeploy) {
    Write-DeployLog -Level INFO -Message 'Phase 2: WDAC Policy Deployment'
    $WDACScript = Join-Path $PSScriptRoot 'New-SovereignWDACPolicy.ps1'
    if (Test-Path $WDACScript) {
        & $WDACScript -Deploy -AuditOnly
        Write-DeployLog -Level SUCCESS -Message 'WDAC policy deployed in audit mode'
    } else {
        Write-DeployLog -Level ERROR -Message "WDAC script not found: $WDACScript"
    }
}

# ─── Phase 3: Log Rotation ──────────────────────────────────────────
if ($LogRotateOnly -or $FullDeploy) {
    Write-DeployLog -Level INFO -Message 'Phase 3: Log Rotation Configuration'
    $RotateScript = Join-Path $PSScriptRoot 'Set-SovereignLogRotation.ps1'
    if (Test-Path $RotateScript) {
        & $RotateScript -Apply
        Write-DeployLog -Level SUCCESS -Message 'Log rotation configured'
    } else {
        Write-DeployLog -Level ERROR -Message "Log rotation script not found: $RotateScript"
    }
}

# ─── Phase 4: Windows Event Forwarding ────────────────────────────
if ($WEFOnly -or $FullDeploy) {
    Write-DeployLog -Level INFO -Message 'Phase 4: Windows Event Forwarding'
    $WEFScript = Join-Path $PSScriptRoot '..' 'SovereignWindowsEventForwarding.ps1'
    if (Test-Path $WEFScript) {
        & $WEFScript -CollectorAddress $CollectorAddress -IntervalSeconds 60
        Write-DeployLog -Level SUCCESS -Message "WEF configured for collector: $CollectorAddress"
    } else {
        Write-DeployLog -Level ERROR -Message "WEF script not found: $WEFScript"
    }
}

# ─── Phase 5: Synthetic Audit ───────────────────────────────────────
if ($AuditOnly -or $FullDeploy) {
    Write-DeployLog -Level INFO -Message 'Phase 5: Synthetic Ingress Audit'
    $AuditScript = Join-Path $PSScriptRoot 'Invoke-SovereignSyntheticAudit.ps1'
    if (Test-Path $AuditScript) {
        & $AuditScript -VerboseOutput
        Write-DeployLog -Level SUCCESS -Message 'Synthetic audit complete'
    } else {
        Write-DeployLog -Level ERROR -Message "Audit script not found: $AuditScript"
    }
}

# ─── Summary ────────────────────────────────────────────────────────
$EndTime = [DateTime]::UtcNow
$Duration = $EndTime - $StartTime
Write-DeployLog -Level INFO -Message "Deployment completed in $($Duration.TotalSeconds.ToString('F2')) seconds"
Write-DeployLog -Level INFO -Message "Review deploy.log and synthetic_audit_report.json for details"
Write-DeployLog -Level INFO -Message "Next steps:"
Write-DeployLog -Level INFO -Message "  1. Review WDAC policy in audit mode (Event Log > CodeIntegrity)"
Write-DeployLog -Level INFO -Message "  2. Switch WDAC to enforcement: re-run New-SovereignWDACPolicy.ps1 without -AuditOnly"
Write-DeployLog -Level INFO -Message "  3. Import SIEM queries from hardening\\siem-queries\\"
Write-DeployLog -Level INFO -Message "  4. Schedule daily synthetic audit via Task Scheduler"
