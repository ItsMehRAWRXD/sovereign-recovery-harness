#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Swarm Orchestrator - Coordinates multi-node task distribution.
.DESCRIPTION
    Reads pending tasks, distributes them to online nodes via REST,
    and tracks completion status with retry and failover logic.
#>
param(
    [string]$QueuePath   = 'C:\RawrXD\SovereignRecovery\swarm_queue.json',
    [string]$NodeApiBase = 'http://localhost:8080',
    [int]$PollSeconds    = 15
)

function Load-Queue {
    if (Test-Path $QueuePath) {
        try { return Get-Content $QueuePath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ tasks=@() } }
    }
    return @{ tasks = @() }
}
function Save-Queue([hashtable]$q) {
    $q | ConvertTo-Json -Depth 5 | Set-Content $QueuePath -Encoding UTF8
}
function Get-OnlineNodes {
    try {
        $resp = Invoke-RestMethod -Uri "$NodeApiBase/api/status" -Method GET -TimeoutSec 5
        return $resp.nodes.PSObject.Properties | ForEach-Object { $_.Value }
    } catch { return @() }
}
function Dispatch-Task([hashtable]$task,[hashtable]$node) {
    try {
        $body = @{ taskId=$task.id; payload=$task.payload } | ConvertTo-Json -Depth 3
        Invoke-RestMethod -Uri "$($node.endpoint)/execute" -Method POST -Body $body -ContentType 'application/json' -TimeoutSec 30 | Out-Null
        $task.status = 'dispatched'
        $task.nodeId = $node.nodeId
        $task.dispatchedAt = [datetime]::UtcNow.ToString('o')
        Write-Host "[SWARM] Dispatched $($task.id) to $($node.nodeId)"
        return $true
    } catch {
        $task.failCount++
        Write-Warning "[SWARM] Dispatch failed for $($task.id): $($_.Exception.Message)"
        return $false
    }
}

Write-Host "[ORCHESTRATOR] Starting swarm loop every ${PollSeconds}s"
while ($true) {
    $queue = Load-Queue
    $pending = $queue.tasks | Where-Object { $_.status -eq 'pending' -or ($_.status -eq 'failed' -and $_.failCount -lt 3) }
    if ($pending) {
        $nodes = Get-OnlineNodes
        $nodeIdx = 0
        foreach ($t in $pending) {
            if ($nodeIdx -ge $nodes.Count) { $nodeIdx = 0 }
            if ($nodes.Count -eq 0) { Write-Warning "[SWARM] No online nodes"; break }
            if (Dispatch-Task $t $nodes[$nodeIdx]) { $nodeIdx++ }
        }
        Save-Queue $queue
    }
    Start-Sleep -Seconds $PollSeconds
}
