#Requires -Version 7.0
$script:Tasks = [System.Collections.ArrayList]::new()
$script:Nodes = [System.Collections.Hashtable]::Synchronized(@{})
$script:Running = $true

function Register-Node {
    param([string]$Name, [string]$Endpoint = 'http://127.0.0.1:8080')
    $script:Nodes[$Name] = @{
        endpoint = $Endpoint
        status = 'online'
        lastSeen = [DateTime]::UtcNow
        tasks = @()
    }
}

function Add-OrchestratorTask {
    param([string]$Name, [scriptblock]$Action, [int]$IntervalSeconds = 60, [string[]]$TargetNodes = @())
    $task = @{
        name = $Name
        action = $Action
        interval = $IntervalSeconds
        targets = $TargetNodes
        lastRun = [DateTime]::MinValue
        runCount = 0
    }
    $script:Tasks.Add($task) | Out-Null
}

function Start-OrchestratorLoop {
    while ($script:Running) {
        $now = [DateTime]::UtcNow
        foreach ($task in $script:Tasks) {
            if (($now - $task.lastRun).TotalSeconds -ge $task.interval) {
                foreach ($node in $task.targets) {
                    if ($script:Nodes.ContainsKey($node) -and $script:Nodes[$node].status -eq 'online') {
                        try {
                            & $task.action
                            $script:Nodes[$node].lastSeen = $now
                        } catch {
                            $script:Nodes[$node].status = 'degraded'
                        }
                    }
                }
                $task.lastRun = $now
                $task.runCount++
            }
        }
        Start-Sleep -Milliseconds 500
    }
}

function Stop-Orchestrator { $script:Running = $false }
function Get-OrchestratorState { return @{ nodes = $script:Nodes; tasks = $script:Tasks.Count } }
