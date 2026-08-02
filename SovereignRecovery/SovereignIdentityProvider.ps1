#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Identity Provider - Local user and role management.
.DESCRIPTION
    Stores users with bcrypt-like PBKDF2 hashes, validates
    credentials, and issues role-based access claims.
#>
param(
    [string]$UserStore = 'C:\RawrXD\SovereignRecovery\users.json',
    [int]$Iterations   = 100000
)

function Load-Users {
    if (Test-Path $UserStore) {
        try { return Get-Content $UserStore -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ users=@{} } }
    }
    return @{ users = @{} }
}
function Save-Users([hashtable]$u) {
    $u | ConvertTo-Json -Depth 5 | Set-Content $UserStore -Encoding UTF8
}
function New-Salt([int]$length=16) {
    $bytes = [byte[]]::new($length)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    return [Convert]::ToBase64String($bytes)
}
function Hash-Password([string]$password,[string]$salt) {
    $pbkdf2 = [System.Security.Cryptography.Rfc2898DeriveBytes]::new(
        $password,
        [Convert]::FromBase64String($salt),
        $Iterations,
        [System.Security.Cryptography.HashAlgorithmName]::SHA256
    )
    $hash = [Convert]::ToBase64String($pbkdf2.GetBytes(32))
    $pbkdf2.Dispose()
    return $hash
}
function New-User([string]$username,[string]$password,[string[]]$roles=@('user')) {
    $store = Load-Users
    if ($store.users.ContainsKey($username)) { throw "User '$username' already exists" }
    $salt = New-Salt
    $store.users[$username] = @{
        salt      = $salt
        hash      = Hash-Password $password $salt
        roles     = $roles
        createdAt = [datetime]::UtcNow.ToString('o')
        lastLogin = $null
    }
    Save-Users $store
    Write-Host "[IDP] Created user $username with roles: $($roles -join ', ')"
}
function Test-Credentials([string]$username,[string]$password) {
    $store = Load-Users
    if (-not $store.users.ContainsKey($username)) { return $false }
    $u = $store.users[$username]
    $testHash = Hash-Password $password $u.salt
    if ($testHash -eq $u.hash) {
        $u.lastLogin = [datetime]::UtcNow.ToString('o')
        Save-Users $store
        return $true
    }
    return $false
}
function Get-UserRoles([string]$username) {
    $store = Load-Users
    if ($store.users.ContainsKey($username)) { return $store.users[$username].roles }
    return @()
}
function Test-Authorization([string]$username,[string]$requiredRole) {
    $roles = Get-UserRoles $username
    return 'admin' -in $roles -or $requiredRole -in $roles
}

Export-ModuleMember -Function New-User,Test-Credentials,Get-UserRoles,Test-Authorization
