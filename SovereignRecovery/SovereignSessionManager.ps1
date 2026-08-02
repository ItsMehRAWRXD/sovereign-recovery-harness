#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Session Manager - Token-based session lifecycle.
.DESCRIPTION
    Creates, validates, and revokes session tokens with TTL,
    sliding expiration, and concurrent session limits.
#>
param(
    [string]$StorePath    = 'C:\RawrXD\SovereignRecovery\sessions.json',
    [int]$DefaultTTLMinutes = 60,
    [int]$MaxSessions     = 100
)

$script:sessions = [System.Collections.Generic.Dictionary[string,hashtable]]::new()
function Load-Sessions {
    if (Test-Path $StorePath) {
        try {
            $raw = Get-Content $StorePath -Raw | ConvertFrom-Json -AsHashtable
            foreach ($k in $raw.Keys) { $script:sessions[$k] = $raw[$k] }
        } catch {}
    }
}
function Save-Sessions {
    $script:sessions | ConvertTo-Json -Depth 3 | Set-Content $StorePath -Encoding UTF8
}
function New-Session([string]$userId,[hashtable]$claims=@{}) {
    if ($script:sessions.Count -ge $MaxSessions) {
        $oldest = $script:sessions.GetEnumerator() | Sort-Object { $_.Value.createdAt } | Select-Object -First 1
        $script:sessions.Remove($oldest.Key)
    }
    $token = [Convert]::ToBase64String([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
    $script:sessions[$token] = @{
        userId    = $userId
        createdAt = [datetime]::UtcNow.ToString('o')
        expiresAt = [datetime]::UtcNow.AddMinutes($DefaultTTLMinutes).ToString('o')
        lastUsed  = [datetime]::UtcNow.ToString('o')
        claims    = $claims
    }
    Save-Sessions
    return $token
}
function Test-Session([string]$token) {
    if (-not $script:sessions.ContainsKey($token)) { return $false }
    $s = $script:sessions[$token]
    if ([datetime]::UtcNow -gt [datetime]::Parse($s.expiresAt)) {
        $script:sessions.Remove($token)
        Save-Sessions
        return $false
    }
    $s.lastUsed = [datetime]::UtcNow.ToString('o')
    $s.expiresAt = [datetime]::UtcNow.AddMinutes($DefaultTTLMinutes).ToString('o')
    Save-Sessions
    return $true
}
function Get-Session([string]$token) {
    if (Test-Session $token) { return $script:sessions[$token] }
    return $null
}
function Revoke-Session([string]$token) {
    $script:sessions.Remove($token)
    Save-Sessions
}
function Revoke-AllForUser([string]$userId) {
    $toRemove = $script:sessions.GetEnumerator() | Where-Object { $_.Value.userId -eq $userId } | ForEach-Object { $_.Key }
    foreach ($k in $toRemove) { $script:sessions.Remove($k) }
    Save-Sessions
}

Load-Sessions
Export-ModuleMember -Function New-Session,Test-Session,Get-Session,Revoke-Session,Revoke-AllForUser
