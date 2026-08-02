#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Crypto Vault - AES-GCM encryption with DPAPI key wrapping.
.DESCRIPTION
    Encrypts/decrypts strings and files using AES-256-GCM.
    Master key is protected via Windows DPAPI for zero-dependency operation.
#>
param(
    [string]$VaultDir = 'C:\RawrXD\SovereignRecovery\vault'
)

function Ensure-VaultDir {
    if (-not (Test-Path $VaultDir)) { New-Item -ItemType Directory -Path $VaultDir -Force | Out-Null }
}
function Get-MasterKeyPath { Join-Path $VaultDir 'master.key' }
function Get-OrCreateMasterKey {
    $path = Get-MasterKeyPath
    if (Test-Path $path) {
        $prot = Get-Content $path -Raw -Encoding Byte
        return [System.Security.Cryptography.ProtectedData]::Unprotect($prot,$null,'CurrentUser')
    }
    $rnd = [byte[]]::new(32)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($rnd)
    $prot = [System.Security.Cryptography.ProtectedData]::Protect($rnd,$null,'CurrentUser')
    Set-Content $path -Value $prot -Encoding Byte
    return $rnd
}
function Encrypt-String([string]$plainText) {
    Ensure-VaultDir
    $key = Get-OrCreateMasterKey
    $aes = [System.Security.Cryptography.AesGcm]::new($key)
    try {
        $nonce = [byte[]]::new(12)
        [System.Security.Cryptography.RandomNumberGenerator]::Fill($nonce)
        $plain = [System.Text.Encoding]::UTF8.GetBytes($plainText)
        $cipher = [byte[]]::new($plain.Length)
        $tag    = [byte[]]::new(16)
        $aes.Encrypt($nonce,$plain,$cipher,$tag)
        $result = $nonce + $tag + $cipher
        return [Convert]::ToBase64String($result)
    } finally { $aes.Dispose() }
}
function Decrypt-String([string]$b64Cipher) {
    Ensure-VaultDir
    $key = Get-OrCreateMasterKey
    $aes = [System.Security.Cryptography.AesGcm]::new($key)
    try {
        $data = [Convert]::FromBase64String($b64Cipher)
        $nonce  = $data[0..11]
        $tag    = $data[12..27]
        $cipher = $data[28..($data.Length-1)]
        $plain  = [byte[]]::new($cipher.Length)
        $aes.Decrypt($nonce,$cipher,$tag,$plain)
        return [System.Text.Encoding]::UTF8.GetString($plain)
    } finally { $aes.Dispose() }
}
function Encrypt-File([string]$inPath,[string]$outPath) {
    $plain = [System.IO.File]::ReadAllBytes($inPath)
    $b64   = [Convert]::ToBase64String($plain)
    $enc   = Encrypt-String $b64
    [System.IO.File]::WriteAllText($outPath,$enc,[System.Text.Encoding]::UTF8)
}
function Decrypt-File([string]$inPath,[string]$outPath) {
    $enc = [System.IO.File]::ReadAllText($inPath,[System.Text.Encoding]::UTF8)
    $b64 = Decrypt-String $enc
    $plain = [Convert]::FromBase64String($b64)
    [System.IO.File]::WriteAllBytes($outPath,$plain)
}

Export-ModuleMember -Function Encrypt-String,Decrypt-String,Encrypt-File,Decrypt-File
