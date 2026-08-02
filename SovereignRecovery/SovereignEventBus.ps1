#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Event Bus - In-memory pub/sub with wildcard filtering.
.DESCRIPTION
    Maintains subscriber lists, routes events by topic pattern,
    and supports synchronous and async handlers.
#>
param()

$script:subscribers = [System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[scriptblock]]]::new()
$script:eventLog = [System.Collections.Generic.List[hashtable]]::new()

function Subscribe-Event([string]$topic,[scriptblock]$handler) {
    if (-not $script:subscribers.ContainsKey($topic)) {
        $script:subscribers[$topic] = [System.Collections.Generic.List[scriptblock]]::new()
    }
    $script:subscribers[$topic].Add($handler)
    Write-Host "[BUS] Subscribed to '$topic'"
}
function Unsubscribe-Event([string]$topic,[scriptblock]$handler) {
    if ($script:subscribers.ContainsKey($topic)) {
        $script:subscribers[$topic].Remove($handler) | Out-Null
    }
}
function Publish-Event([string]$topic,[object]$payload) {
    $evt = @{
        topic     = $topic
        payload   = $payload
        timestamp = [datetime]::UtcNow.ToString('o')
    }
    $script:eventLog.Add($evt)
    if ($script:eventLog.Count -gt 10000) { $script:eventLog.RemoveAt(0) }
    foreach ($k in $script:subscribers.Keys) {
        if ($topic -like $k -or $k -like $topic) {
            foreach ($h in $script:subscribers[$k]) {
                try {
                    & $h $payload
                } catch {
                    Write-Warning "[BUS] Handler error on '$topic': $($_.Exception.Message)"
                }
            }
        }
    }
}
function Get-EventHistory([string]$filter='*',[int]$take=100) {
    return $script:eventLog | Where-Object { $_.topic -like $filter } | Select-Object -Last $take
}
function Clear-EventHistory {
    $script:eventLog.Clear()
}

Export-ModuleMember -Function Subscribe-Event,Unsubscribe-Event,Publish-Event,Get-EventHistory,Clear-EventHistory
