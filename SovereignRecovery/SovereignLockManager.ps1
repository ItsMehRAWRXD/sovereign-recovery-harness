#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Lock Manager - Distributed advisory locking.
.DESCRIPTION
    Creates file-based locks with TTL and owner tracking.
    Supports blocking and non-blocking acquire with automatic expiry.
#>
param(
    [string]$LockDir = 'C:\RawrXD\SovereignRecovery\locks'
)

function Ensure-LockDir {
    if (-not (Test-Path $LockDir)) { New-Item -ItemType Directory -Path $LockDir -Force | Out-Null }
}
function Get-LockPath([string]$name) { return Join-Path $LockDir "$name.lock" }
function Acquire-Lock([string]$name,[int]$ttlSeconds=60,[switch]$Wait) {
    Ensure-LockDir
    $path = Get-LockPath $name
    $owner = "$env:COMPUTERNAME-$PID"
    $deadline = [datetime]::UtcNow.AddSeconds(30)
    while ($true) {
        if (-not (Test-Path $path)) {
            @{ owner=$owner; acquiredAt=[datetime]::UtcNow.ToString('o'); ttl=$ttlSeconds } | ConvertTo-Json -Compress | Set-Content $path -Encoding UTF8 -NoNewline
            return $true
        }
        try {
            $existing = Get-Content $path -Raw | ConvertFrom-Json
            $expiry = [datetime]::Parse($existing.acquiredAt).AddSeconds($existing.ttl)
            if ([datetime]::UtcNow -gt $expiry) {
                Remove-Item $path -Force
                continue
            }
        } catch { Remove-Item $path -Force; continue }
        if (-not $Wait) { return $false }
        if ([datetime]::UtcNow -gt $deadline) { return $false }
        Start-Sleep -Milliseconds 100
    }
}
function Release-Lock([string]$name) {
    $path = Get-LockPath $name
    if (Test-Path $path) { Remove-Item $path -Force }
}
function Test-Lock([string]$name) {
    $path = Get-LockPath $name
    if (-not (Test-Path $path)) { return $false }
    try {
        $existing = Get-Content $path -Raw | ConvertFrom-Json
        $expiry = [datetime]::Parse($existing.acquiredAt).AddSeconds($existing.ttl)
        return [datetime]::UtcNow -lt $expiry
    } catch { return $false }
}

Export-ModuleMember -Function Acquire-Lock,Release-Lock,Test-Lock
