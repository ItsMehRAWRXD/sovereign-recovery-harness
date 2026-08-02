#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Auto Scaler - Horizontal scaling decision engine.
.DESCRIPTION
    Monitors queue depth and CPU, decides to spawn or terminate
    worker processes based on configurable thresholds.
#>
param(
    [string]$ScaleConfig = 'C:\RawrXD\SovereignRecovery\autoscaler.json',
    [int]$PollSeconds    = 30
)

function Load-Config {
    if (Test-Path $ScaleConfig) {
        try { return Get-Content $ScaleConfig -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ minWorkers=1; maxWorkers=10; scaleUpCpu=70; scaleDownCpu=20; scaleUpQueue=50 } }
    }
    return @{ minWorkers=1; maxWorkers=10; scaleUpCpu=70; scaleDownCpu=20; scaleUpQueue=50 }
}
function Get-WorkerCount {
    return (Get-Process | Where-Object { $_.ProcessName -like '*SovereignStreamProcessor*' }).Count
}
function Get-QueueDepth {
    $q = if (Test-Path 'C:\RawrXD\SovereignRecovery\job_queue.jsonl') {
        (Get-Content 'C:\RawrXD\SovereignRecovery\job_queue.jsonl' | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.status -eq 'pending' }).Count
    } else { 0 }
    return $q
}
function Get-AvgCpu {
    try {
        $c = Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples 1
        return [math]::Round($c.CounterSamples[0].CookedValue,2)
    } catch { return 0 }
}
function Scale-Up([hashtable]$cfg) {
    $current = Get-WorkerCount
    if ($current -lt $cfg.maxWorkers) {
        Start-Process pwsh -ArgumentList '-NoProfile','-File','C:\RawrXD\SovereignRecovery\SovereignStreamProcessor.ps1' -WindowStyle Hidden
        Write-Host "[AUTOSCALE] Scaled up to $($current+1) workers"
    }
}
function Scale-Down([hashtable]$cfg) {
    $current = Get-WorkerCount
    if ($current -gt $cfg.minWorkers) {
        $proc = Get-Process | Where-Object { $_.ProcessName -like '*SovereignStreamProcessor*' } | Select-Object -First 1
        if ($proc) { Stop-Process -Id $proc.Id -Force; Write-Host "[AUTOSCALE] Scaled down to $($current-1) workers" }
    }
}

Write-Host "[AUTOSCALE] Starting loop every ${PollSeconds}s"
while ($true) {
    $cfg = Load-Config
    $cpu = Get-AvgCpu
    $queue = Get-QueueDepth
    $workers = Get-WorkerCount
    Write-Host "[AUTOSCALE] CPU:${cpu}% Queue:$queue Workers:$workers"
    if ($cpu -gt $cfg.scaleUpCpu -or $queue -gt $cfg.scaleUpQueue) {
        Scale-Up $cfg
    } elseif ($cpu -lt $cfg.scaleDownCpu -and $queue -eq 0 -and $workers -gt $cfg.minWorkers) {
        Scale-Down $cfg
    }
    Start-Sleep -Seconds $PollSeconds
}
