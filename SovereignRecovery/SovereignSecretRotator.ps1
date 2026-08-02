#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Secret Rotator - Automatic credential rotation with grace periods.
.DESCRIPTION
    Generates new secrets, updates consumers with dual-key support,
    and retires old keys after a configurable grace period.
#>
param(
    [string]$SecretStore  = 'C:\RawrXD\SovereignRecovery\secrets.json',
    [int]$GracePeriodHours = 24
)

function Load-Store {
    if (Test-Path $SecretStore) {
        try { return Get-Content $SecretStore -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ secrets=@{} } }
    }
    return @{ secrets = @{} }
}
function Save-Store([hashtable]$s) {
    $s | ConvertTo-Json -Depth 5 | Set-Content $SecretStore -Encoding UTF8
}
function New-RandomSecret([int]$length=32) {
    $bytes = [byte[]]::new($length)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    return [Convert]::ToBase64String($bytes)
}
function Rotate-Secret([string]$name) {
    $store = Load-Store
    if (-not $store.secrets.ContainsKey($name)) {
        $store.secrets[$name] = @{ current=$null; previous=$null; rotatedAt=$null }
    }
    $sec = $store.secrets[$name]
    $sec.previous = $sec.current
    $sec.current = New-RandomSecret
    $sec.rotatedAt = [datetime]::UtcNow.ToString('o')
    $sec.previousValidUntil = [datetime]::UtcNow.AddHours($GracePeriodHours).ToString('o')
    Save-Store $store
    Write-Host "[SECRET] Rotated $name, previous valid until $($sec.previousValidUntil)"
    return $sec.current
}
function Get-Secret([string]$name,[switch]$AllowPrevious) {
    $store = Load-Store
    if (-not $store.secrets.ContainsKey($name)) { return $null }
    $sec = $store.secrets[$name]
    if ($AllowPrevious -and $sec.previous -and [datetime]::UtcNow -lt [datetime]::Parse($sec.previousValidUntil)) {
        return @{ current=$sec.current; previous=$sec.previous }
    }
    return @{ current=$sec.current; previous=$null }
}
function Revoke-OldSecrets {
    $store = Load-Store
    $now = [datetime]::UtcNow
    foreach ($k in $store.secrets.Keys) {
        $sec = $store.secrets[$k]
        if ($sec.previous -and $sec.previousValidUntil -and $now -gt [datetime]::Parse($sec.previousValidUntil)) {
            $sec.previous = $null
            $sec.previousValidUntil = $null
            Write-Host "[SECRET] Revoked old key for $k"
        }
    }
    Save-Store $store
}

Export-ModuleMember -Function Rotate-Secret,Get-Secret,Revoke-OldSecrets
