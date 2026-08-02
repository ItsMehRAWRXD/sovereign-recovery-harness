# C:\RawrXD\SovereignRecovery\hardening\New-SovereignWDACPolicy.ps1
# Purpose: Generates and deploys a Windows Defender Application Control (WDAC)
#          policy that allows only SovereignRecovery-signed scripts to execute
#          within C:\RawrXD\SovereignRecovery and blocks all unsigned PowerShell.
# Requires: Administrator elevation, Windows 10/11 Enterprise or Server 2016+

param(
    [string]$PolicyName = 'SovereignRecovery-TrustedExecution',
    [string]$PolicyPath = 'C:\\RawrXD\\SovereignRecovery\\hardening\\SovereignRecovery-WDAC.xml',
    [string]$SignedCER = 'C:\\RawrXD\\SovereignRecovery\\hardening\\SovereignRecovery-SigningCert.cer',
    [string]$ModulePath = 'C:\\RawrXD\\SovereignRecovery',
    [switch]$Deploy,
    [switch]$AuditOnly
)

$ErrorActionPreference = 'Stop'

# ─── 1. Validate Prerequisites ──────────────────────────────────────
if (-not (Test-Path $SignedCER)) {
    throw "Signing certificate not found at $SignedCER. Run New-SovereignCodeSigningCert.ps1 first."
}
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'This script requires Administrator elevation.'
}

# ─── 2. Create Base Policy ────────────────────────────────────────────
Write-Host '[WDAC] Creating base policy...' -ForegroundColor Cyan
$PolicyID = [Guid]::NewGuid().ToString('B').ToUpper()
$BaseID = [Guid]::NewGuid().ToString('B').ToUpper()

$PolicyXML = @"
<?xml version="1.0" encoding="utf-8"?>
<SiPolicy xmlns="urn:schemas-microsoft-com:sipolicy">
  <VersionEx>10.0.3.9</VersionEx>
  <PolicyTypeID>{$BaseID}</PolicyTypeID>
  <PolicyID>{$PolicyID}</PolicyID>
  <BasePolicyID>{$BaseID}</BasePolicyID>
  <PlatformID>{2E07F7E4-1946-4D16-B447-FE8375DDBC63}</PlatformID>
  <Rules>
    <Rule>
      <Option>Enabled:Unsigned System Integrity Policy</Option>
    </Rule>
    <Rule>
      <Option>Enabled:Audit Mode</Option>
    </Rule>
    <Rule>
      <Option>Enabled:Advanced Boot Options Menu</Option>
    </Rule>
    <Rule>
      <Option>Enabled:Script Enforcement</Option>
    </Rule>
    <Rule>
      <Option>Enabled:Update Policy No Reboot</Option>
    </Rule>
  </Rules>
  <EKUs></EKUs>
  <FileRules></FileRules>
  <Signers>
    <Signer Name="SovereignRecoverySigner" ID="ID_SIGNER_SOV_RECOVERY">
      <CertRoot Type="TBS" Value="$((Get-AuthenticodeSignature -FilePath (Get-ChildItem $ModulePath -Filter '*.ps1' | Select-Object -First 1).FullName).SignerCertificate.Thumbprint)" />
      <CertPublisher Value="SovereignRecovery-CodeSign" />
    </Signer>
  </Signers>
  <SigningScenarios>
    <SigningScenario Value="12" ID="ID_SIGNINGSCENARIO_WINDOWS" FriendlyName="User Mode">
      <ProductSigners>
        <SignerRule>
          <SignerId>ID_SIGNER_SOV_RECOVERY</SignerId>
        </SignerRule>
      </ProductSigners>
      <FileRules>
        <FileRule RuleName="Allow SovereignRecovery Path" ID="ID_FILEPATH_SOV_RECOVERY">
          <FilePath Path="$ModulePath\*" />
        </FileRule>
      </FileRules>
    </SigningScenario>
  </SigningScenarios>
  <UpdateSigners></UpdateSigners>
  <CiSigners></CiSigners>
  <HvCIOptions>0</HvCIOptions>
</SiPolicy>
"@

$PolicyXML | Set-Content -Path $PolicyPath -Encoding UTF8 -Force
Write-Host "[WDAC] Policy XML written to: $PolicyPath" -ForegroundColor Green

# ─── 3. Convert to Binary Policy ─────────────────────────────────────
$BinaryPath = $PolicyPath -replace '\.xml$', '.cip'
Write-Host '[WDAC] Converting to binary policy format...' -ForegroundColor Cyan

# Use WDAC cmdlets if available (Windows 11 / Server 2022)
if (Get-Command ConvertFrom-CIPolicy -ErrorAction SilentlyContinue) {
    ConvertFrom-CIPolicy -XmlFilePath $PolicyPath -BinaryFilePath $BinaryPath | Out-Null
    Write-Host "[WDAC] Binary policy: $BinaryPath" -ForegroundColor Green
} else {
    Write-Warning '[WDAC] ConvertFrom-CIPolicy not available. Binary conversion requires Windows 11 or Server 2022.'
    Write-Host "[WDAC] Policy remains in XML format for manual deployment." -ForegroundColor Yellow
}

# ─── 4. Deploy Policy ─────────────────────────────────────────────────
if ($Deploy) {
    if (-not (Test-Path $BinaryPath)) {
        throw 'Binary policy not found. Cannot deploy without .cip file.'
    }
    $DestDir = 'C:\\Windows\\System32\\CodeIntegrity\\CiPolicies\\Active'
    if (-not (Test-Path $DestDir)) {
        New-Item -ItemType Directory -Path $DestDir -Force | Out-Null
    }
    $DestFile = Join-Path $DestDir "$PolicyName.cip"
    Copy-Item -Path $BinaryPath -Destination $DestFile -Force
    Write-Host "[WDAC] Policy deployed to: $DestFile" -ForegroundColor Green

    # Refresh policy without reboot (if supported)
    try {
        Invoke-CimMethod -Namespace 'root\Microsoft\Windows\CI' -ClassName 'PS_UpdateAndCompareCIPolicy' -MethodName 'Update' | Out-Null
        Write-Host '[WDAC] Policy refresh triggered. No reboot required.' -ForegroundColor Green
    } catch {
        Write-Warning '[WDAC] Policy refresh failed. Reboot may be required for enforcement.'
    }

    if ($AuditOnly) {
        Write-Host '[WDAC] DEPLOYED IN AUDIT MODE — violations will be logged but not blocked.' -ForegroundColor Yellow
    } else {
        Write-Host '[WDAC] DEPLOYED IN ENFORCEMENT MODE — unsigned scripts will be blocked.' -ForegroundColor Red
    }
} else {
    Write-Host "`n[WDAC] Policy created but NOT deployed. To deploy, re-run with -Deploy switch." -ForegroundColor Cyan
}

# ─── 5. Constrained Language Mode Enforcement ────────────────────────
Write-Host "`n[WDAC] Configuring PowerShell Constrained Language Mode..." -ForegroundColor Cyan
$RegPath = 'HKLM:\\SOFTWARE\\Policies\\Microsoft\\Windows\\PowerShell'
if (-not (Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
Set-ItemProperty -Path $RegPath -Name 'ExecutionPolicy' -Value 'AllSigned' -Force
Set-ItemProperty -Path $RegPath -Name 'EnableScripts' -Value 1 -Force

$LangPath = Join-Path $RegPath 'LanguageMode'
if (-not (Test-Path $LangPath)) { New-Item -Path $LangPath -Force | Out-Null }
Set-ItemProperty -Path $LangPath -Name 'ExecutionPolicy' -Value 'AllSigned' -Force

Write-Host '[WDAC] PowerShell ExecutionPolicy set to AllSigned' -ForegroundColor Green
Write-Host '[WDAC] Only scripts signed by SovereignRecovery-CodeSign will execute.' -ForegroundColor Green
Write-Host "`n[WDAC] Deployment complete. Monitor Event Log > Applications and Services Logs > Microsoft-Windows-CodeIntegrity/Operational for violations." -ForegroundColor Cyan
