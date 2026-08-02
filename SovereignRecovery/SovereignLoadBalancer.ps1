#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Load Balancer - Round-robin and least-connections distribution.
.DESCRIPTION
    Maintains a pool of backend endpoints, distributes incoming
    requests, and removes unhealthy nodes from rotation.
#>
param(
    [string[]]$Backends    = @('http://localhost:8080','http://localhost:8082'),
    [string]$HealthPath    = '/api/status',
    [int]$HealthInterval   = 15,
    [string]$Algorithm     = 'round_robin'
)

$script:pool = [System.Collections.Generic.List[hashtable]]::new()
$script:index = 0
$script:connections = @{}

function Initialize-Pool {
    $script:pool.Clear()
    foreach ($b in $Backends) {
        $script:pool.Add(@{ endpoint=$b; healthy=$true; lastCheck=$null; failCount=0 })
        $script:connections[$b] = 0
    }
}
function Test-Backend([hashtable]$node) {
    try {
        $resp = Invoke-RestMethod -Uri "$($node.endpoint)$HealthPath" -Method GET -TimeoutSec 5
        $node.healthy = $true
        $node.failCount = 0
        $node.lastCheck = [datetime]::UtcNow.ToString('o')
    } catch {
        $node.failCount++
        if ($node.failCount -ge 3) { $node.healthy = $false }
        $node.lastCheck = [datetime]::UtcNow.ToString('o')
    }
}
function Get-NextBackend {
    $healthy = $script:pool | Where-Object { $_.healthy }
    if ($healthy.Count -eq 0) { throw "No healthy backends available" }
    if ($Algorithm -eq 'least_connections') {
        $min = ($healthy | Measure-Object -Property { $script:connections[$_.endpoint] } -Minimum).Minimum
        return ($healthy | Where-Object { $script:connections[$_.endpoint] -eq $min } | Select-Object -First 1).endpoint
    }
    $idx = $script:index % $healthy.Count
    $script:index++
    return $healthy[$idx].endpoint
}
function Invoke-ProxiedRequest([string]$method,[string]$path,[string]$body='') {
    $backend = Get-NextBackend
    $script:connections[$backend]++
    try {
        $uri = "$backend$path"
        if ($body) {
            $resp = Invoke-RestMethod -Uri $uri -Method $method -Body $body -ContentType 'application/json' -TimeoutSec 30
        } else {
            $resp = Invoke-RestMethod -Uri $uri -Method $method -TimeoutSec 30
        }
        return $resp
    } finally {
        $script:connections[$backend]--
    }
}

Initialize-Pool
Export-ModuleMember -Function Get-NextBackend,Invoke-ProxiedRequest,Initialize-Pool
