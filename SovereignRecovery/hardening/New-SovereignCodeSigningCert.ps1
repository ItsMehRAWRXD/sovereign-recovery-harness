# C:\RawrXD\SovereignRecovery\hardening\New-SovereignCodeSigningCert.ps1
# Purpose: Generates a self-signed code-signing certificate, signs all 79
#          SovereignRecovery .ps1 files, and exports the public cert for WDAC.
# Requires: Administrator elevation

param(
    [string]$CertStore = 'Cert:\\LocalMachine\\My',
    [string]$CertSubject = 'CN=SovereignRecovery-CodeSign',
    [string]$CertFriendlyName = 'SovereignRecovery Code Signing',
    [int]$CertValidityYears = 5,
    [string]$ExportPath = 'C:\\RawrXD\\SovereignRecovery\\hardening\\SovereignRecovery-SigningCert.cer',
    [string]$ModulePath = 'C:\\RawrXD\\SovereignRecovery'
)

$ErrorActionPreference = 'Stop'

# ─── 1. Generate Code-Signing Certificate ───────────────────────────
Write-Host '[CERT] Generating code-signing certificate...' -ForegroundColor Cyan
$Cert = New-SelfSignedCertificate `
    -Subject $CertSubject `
    -KeyUsage DigitalSignature `
    -KeyUsageProperty Sign `
    -KeyAlgorithm RSA `
    -KeyLength 4096 `
    -Type CodeSigningCert `
    -CertStoreLocation $CertStore `
    -FriendlyName $CertFriendlyName `
    -NotAfter (Get-Date).AddYears($CertValidityYears) `
    -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3')

Write-Host "[CERT] Created thumbprint: $($Cert.Thumbprint)" -ForegroundColor Green

# ─── 2. Export Public Certificate ─────────────────────────────────────
$Cert | Export-Certificate -FilePath $ExportPath -Type CERT | Out-Null
Write-Host "[CERT] Exported public cert to: $ExportPath" -ForegroundColor Green

# ─── 3. Sign All .ps1 Files ───────────────────────────────────────────
$Scripts = Get-ChildItem -Path $ModulePath -Filter '*.ps1' -Recurse
$Signed = 0
$Failed = 0

foreach ($Script in $Scripts) {
    try {
        Set-AuthenticodeSignature -FilePath $Script.FullName -Certificate $Cert -TimestampServer 'http://timestamp.digicert.com' | Out-Null
        $Signed++
    } catch {
        Write-Warning "[SIGN] Failed to sign $($Script.Name): $($_.Exception.Message)"
        $Failed++
    }
}

Write-Host "[SIGN] Signed $Signed files | Failed: $Failed" -ForegroundColor Green

# ─── 4. Verify Signatures ─────────────────────────────────────────────
$Verified = 0
$Invalid = 0
foreach ($Script in $Scripts) {
    $Sig = Get-AuthenticodeSignature -FilePath $Script.FullName
    if ($Sig.Status -eq 'Valid') { $Verified++ } else { $Invalid++; Write-Warning "[VERIFY] $($Script.Name): $($Sig.Status)" }
}
Write-Host "[VERIFY] Valid: $Verified | Invalid: $Invalid" -ForegroundColor Green

# ─── 5. Output Thumbprint for WDAC Policy ─────────────────────────────
Write-Host "`n[CERT] Use this thumbprint in your WDAC policy:" -ForegroundColor Cyan
Write-Host "  Thumbprint: $($Cert.Thumbprint)" -ForegroundColor Yellow
Write-Host "  Subject:    $($Cert.Subject)" -ForegroundColor Yellow
Write-Host "  Public CER: $ExportPath" -ForegroundColor Yellow
Write-Host "`n[CERT] Next step: run New-SovereignWDACPolicy.ps1 to deploy application control." -ForegroundColor Cyan
