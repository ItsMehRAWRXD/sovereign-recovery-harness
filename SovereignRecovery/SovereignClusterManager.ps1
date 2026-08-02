#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Cluster Manager - Leader election and membership protocol.
.DESCRIPTION
    Implements a simple bully-algorithm leader election over
    REST heartbeats. Tracks cluster members and coordinates failover.
#>
param(
    [string]$NodeId       = $env:COMPUTERNAME,
    [string]$ClusterState = 'C:\RawrXD\SovereignRecovery\cluster_state.json',
    [string[]]$Peers      = @('http://localhost:8081','http://localhost:8082'),
    [int]$HeartbeatSeconds  = 5
)

function Load-State {
    if (Test-Path $ClusterState) {
        try { return Get-Content $ClusterState -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ members=@{}; leader=$null } }
    }
    return @{ members = @{}; leader = $null }
}
function Save-State([hashtable]$s) {
    $s | ConvertTo-Json -Depth 5 | Set-Content $ClusterState -Encoding UTF8
}
function Get-LeaderId {
    $state = Load-State
    return $state.leader
}
function AmILeader {
    return (Get-LeaderId) -eq $NodeId
}
function Announce-Leader {
    $state = Load-State
    $state.leader = $NodeId
    $state.members[$NodeId] = @{ lastSeen=[datetime]::UtcNow.ToString('o'); endpoint="http://localhost:8080"; status='leader' }
    Save-State $state
    Write-Host "[CLUSTER] I am leader ($NodeId)"
}
function Challenge-Leader {
    foreach ($p in $Peers) {
        try {
            $resp = Invoke-RestMethod -Uri "$p/api/status" -Method GET -TimeoutSec 3
            if ($resp.nodeId -gt $NodeId) { return $false }
        } catch {}
    }
    return $true
}
function Send-Heartbeat {
    $state = Load-State
    $state.members[$NodeId] = @{ lastSeen=[datetime]::UtcNow.ToString('o'); endpoint="http://localhost:8080"; status='member' }
    foreach ($p in $Peers) {
        try {
            $body = @{ nodeId=$NodeId; timestamp=[datetime]::UtcNow.ToString('o') } | ConvertTo-Json -Compress
            Invoke-RestMethod -Uri "$p/cluster/heartbeat" -Method POST -Body $body -ContentType 'application/json' -TimeoutSec 3 | Out-Null
        } catch {}
    }
    Save-State $state
}
function Receive-Heartbeat([string]$fromNode,[string]$timestamp) {
    $state = Load-State
    $state.members[$fromNode] = @{ lastSeen=$timestamp; status='member' }
    Save-State $state
}
function Prune-DeadMembers {
    $state = Load-State
    $cutoff = [datetime]::UtcNow.AddSeconds(-$HeartbeatSeconds * 3)
    $dead = $state.members.Keys | Where-Object { $_ -ne $NodeId -and [datetime]::Parse($state.members[$_].lastSeen) -lt $cutoff }
    foreach ($d in $dead) {
        $state.members.Remove($d)
        Write-Host "[CLUSTER] Pruned dead member $d"
    }
    if ($state.leader -in $dead) {
        $state.leader = $null
        Write-Warning "[CLUSTER] Leader lost, triggering election"
    }
    Save-State $state
}
function Run-Election {
    if (Challenge-Leader) {
        Announce-Leader
    }
}

Write-Host "[CLUSTER] Node $NodeId starting, peers: $($Peers -join ', ')"
while ($true) {
    Prune-DeadMembers
    if (-not (AmILeader) -and -not (Get-LeaderId)) {
        Run-Election
    }
    Send-Heartbeat
    Start-Sleep -Seconds $HeartbeatSeconds
}
