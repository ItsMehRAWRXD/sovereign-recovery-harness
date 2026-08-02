#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Node Registry - Distributed node discovery and health tracking.
.DESCRIPTION
    Maintains a registry of swarm nodes with heartbeat timestamps,
    capability flags, and automatic stale-node pruning.
#>
param(
    [string]$RegistryPath = 'C:\RawrXD\SovereignRecovery\nodes.json',
    [int]$StaleSeconds    = 300,
    [switch]$Show
)

function Load-Registry {
    if (Test-Path $RegistryPath) {
        try { return Get-Content $RegistryPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{} }
    }
    return @{}
}
function Save-Registry([hashtable]$reg) {
    $dir = Split-Path $RegistryPath
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $reg | ConvertTo-Json -Depth 5 | Set-Content $RegistryPath -Encoding UTF8
}
function Register-Node([string]$NodeId,[string]$Endpoint,[string[]]$Capabilities) {
    $reg = Load-Registry
    $reg[$NodeId] = @{
        endpoint     = $Endpoint
        capabilities = $Capabilities
        lastSeen     = [datetime]::UtcNow.ToString('o')
        status       = 'online'
    }
    Save-Registry $reg
    Write-Host "[REGISTRY] Registered $NodeId at $Endpoint"
}
function Unregister-Node([string]$NodeId) {
    $reg = Load-Registry
    if ($reg.ContainsKey($NodeId)) {
        $reg.Remove($NodeId)
        Save-Registry $reg
        Write-Host "[REGISTRY] Removed $NodeId"
    }
}
function Get-OnlineNodes {
    $reg = Load-Registry
    $cutoff = [datetime]::UtcNow.AddSeconds(-$StaleSeconds)
    $online = @{}
    foreach ($k in $reg.Keys) {
        $last = [datetime]::Parse($reg[$k].lastSeen)
        if ($last -gt $cutoff) { $online[$k] = $reg[$k] }
        else { $reg[$k].status = 'stale' }
    }
    Save-Registry $reg
    return $online
}
function Prune-StaleNodes {
    $reg = Load-Registry
    $cutoff = [datetime]::UtcNow.AddSeconds(-$StaleSeconds)
    $stale = $reg.Keys | Where-Object { [datetime]::Parse($reg[$_].lastSeen) -lt $cutoff }
    foreach ($s in $stale) { $reg.Remove($s); Write-Host "[PRUNE] Removed stale node $s" }
    Save-Registry $reg
}

if ($Show) {
    $nodes = Get-OnlineNodes
    $nodes.GetEnumerator() | ForEach-Object {
        $n = $_.Value
        Write-Host ('{0,-12} {1,-22} {2,-10} {3}' -f $_.Key,$n.endpoint,$n.status,($n.capabilities -join ','))
    }
}
