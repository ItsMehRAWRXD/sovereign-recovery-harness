#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Task Scheduler - Cron-like background job scheduler.
.DESCRIPTION
    Reads a task manifest JSON and executes PowerShell scripts
    on intervals or at specific times with retry logic.
#>
param(
    [string]$ManifestPath = 'C:\RawrXD\SovereignRecovery\tasks.json',
    [int]$PollSeconds     = 30
)

function Load-Manifest {
    if (Test-Path $ManifestPath) {
        try { return Get-Content $ManifestPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{} }
    }
    return @{ tasks = @() }
}
function Save-Manifest([hashtable]$m) {
    $m | ConvertTo-Json -Depth 5 | Set-Content $ManifestPath -Encoding UTF8
}
function Invoke-Task([hashtable]$task) {
    $task.lastRun = [datetime]::UtcNow.ToString('o')
    $task.runCount++
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        if ($task.scriptPath -and (Test-Path $task.scriptPath)) {
            & $task.scriptPath @($task.arguments)
        } elseif ($task.inlineScript) {
            [scriptblock]::Create($task.inlineScript).Invoke()
        }
        $sw.Stop()
        $task.lastDurationMs = $sw.ElapsedMilliseconds
        $task.lastStatus = 'success'
        $task.failCount = 0
        Write-Host "[TASK] $($task.name) completed in $($sw.ElapsedMilliseconds)ms"
    } catch {
        $task.lastStatus = 'failed'
        $task.failCount++
        $task.lastError = $_.Exception.Message
        Write-Warning "[TASK] $($task.name) FAILED: $($_.Exception.Message)"
        if ($task.failCount -ge ($task.maxRetries -as [int])) {
            $task.enabled = $false
            Write-Warning "[TASK] $($task.name) DISABLED after max retries"
        }
    }
    Save-Manifest (Load-Manifest)
}
function Test-ShouldRun([hashtable]$task) {
    if (-not $task.enabled) { return $false }
    $last = if ($task.lastRun) { [datetime]::Parse($task.lastRun) } else { [datetime]::MinValue }
    $interval = [timespan]::FromSeconds($task.intervalSeconds)
    return ([datetime]::UtcNow - $last) -ge $interval
}

Write-Host "[SCHEDULER] Starting poll loop every ${PollSeconds}s..."
while ($true) {
    $manifest = Load-Manifest
    foreach ($t in $manifest.tasks) {
        if (Test-ShouldRun $t) {
            Invoke-Task $t
        }
    }
    Start-Sleep -Seconds $PollSeconds
}
