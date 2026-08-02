#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Failover Manager - Active-passive node failover coordinator.
.DESCRIPTION
    Monitors primary node health via heartbeat. Promotes replica
    to primary on failure, updates DNS/registry, and alerts operators.
#>
param(
    [string]$PrimaryEndpoint  = 'http://localhost:8080',
    [string]$ReplicaEndpoint  = 'http://localhost:8082',
    [string]$StatePath        = 'C:\RawrXD\SovereignRecovery\failover_state.json',
    [int]$HeartbeatInterval   = 10,
    [int]$MissedThreshold     = 3
)

function Load-State {
    if (Test-Path $StatePath) {
        try { return Get-Content $StatePath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ role='primary'; activeEndpoint=$PrimaryEndpoint; misses=0 } }
    }
    return @{ role='primary'; activeEndpoint=$PrimaryEndpoint; misses=0 }
}
function Save-State([hashtable]$s) {
    $s | ConvertTo-Json -Depth 3 | Set-Content $StatePath -Encoding UTF8
}
function Test-Endpoint([string]$uri) {
    try {
        $resp = Invoke-RestMethod -Uri "$uri/api/status" -Method GET -TimeoutSec 5
        return $true
    } catch { return $false }
}
function Promote-Replica {
    Write-Host "[FAILOVER] Promoting replica to PRIMARY"
    $state = Load-State
    $state.role = 'primary'
    $state.activeEndpoint = $ReplicaEndpoint
    $state.promotedAt = [datetime]::UtcNow.ToString('o')
    Save-State $state
    $registryPath = 'HKLM:\SOFTWARE\SovereignRecovery\Failover'
    if (-not (Test-Path $registryPath)) {
        New-Item -Path $registryPath -Force | Out-Null
    }
    Set-ItemProperty -Path $registryPath -Name 'ActiveEndpoint' -Value $ReplicaEndpoint -Force
    Set-ItemProperty -Path $registryPath -Name 'LastFailover' -Value $state.promotedAt -Force
    Set-ItemProperty -Path $registryPath -Name 'Role' -Value 'primary' -Force
    $hostsPath = 'C:\Windows\System32\drivers\etc\hosts'
    $hostEntry = "127.0.0.1`tsovereign-primary.local"
    $currentHosts = Get-Content $hostsPath -Raw -ErrorAction SilentlyContinue
    if ($currentHosts -notmatch 'sovereign-primary\.local') {
        Add-Content -Path $hostsPath -Value $hostEntry -Encoding UTF8 -Force
    }
    Add-Content 'C:\RawrXD\SovereignRecovery\failover.log' -Value "[$(Get-Date -Format o)] FAILOVER to $ReplicaEndpoint" -Encoding UTF8
}
function Demote-ToReplica {
    Write-Host "[FAILOVER] Demoting to REPLICA"
    $state = Load-State
    $state.role = 'replica'
    $state.activeEndpoint = $PrimaryEndpoint
    Save-State $state
}

$state = Load-State
Write-Host "[FAILOVER] Starting as $($state.role), active=$($state.activeEndpoint)"
while ($true) {
    $alive = Test-Endpoint $PrimaryEndpoint
    $state = Load-State
    if ($alive) {
        if ($state.misses -gt 0) {
            $state.misses = 0
            Save-State $state
            Write-Host "[FAILOVER] Primary recovered"
        }
    } else {
        $state.misses++
        Save-State $state
        Write-Warning "[FAILOVER] Primary missed $($state.misses)/$MissedThreshold"
        if ($state.misses -ge $MissedThreshold -and $state.role -ne 'primary') {
            Promote-Replica
        }
    }
    Start-Sleep -Seconds $HeartbeatInterval
}
