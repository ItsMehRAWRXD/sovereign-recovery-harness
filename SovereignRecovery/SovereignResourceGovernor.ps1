#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Resource Governor - CPU and memory throttling for workers.
.DESCRIPTION
    Monitors system resources and pauses or throttles background
    jobs when thresholds are exceeded to preserve foreground performance.
#>
param(
    [int]$CpuThreshold   = 80,
    [int]$MemThreshold   = 85,
    [int]$PollSeconds    = 10,
    [string]$GovernConfig = 'C:\RawrXD\SovereignRecovery\governor.json'
)

function Load-Config {
    if (Test-Path $GovernConfig) {
        try { return Get-Content $GovernConfig -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ workers=@() } }
    }
    return @{ workers = @() }
}
function Save-Config([hashtable]$cfg) {
    $cfg | ConvertTo-Json -Depth 5 | Set-Content $GovernConfig -Encoding UTF8
}
function Get-SystemCpu {
    $counters = Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples 1 -ErrorAction SilentlyContinue
    if ($counters) { return [math]::Round($counters.CounterSamples[0].CookedValue,2) }
    return 0
}
function Get-SystemMemory {
    $os = Get-CimInstance Win32_OperatingSystem
    $used = $os.TotalVisibleMemorySize - $os.FreePhysicalMemory
    return [math]::Round(($used / $os.TotalVisibleMemorySize) * 100,2)
}
function Pause-Worker([hashtable]$worker) {
    if (-not $worker.paused) {
        $worker.paused = $true
        $worker.pausedAt = [datetime]::UtcNow.ToString('o')
        Write-Host "[GOVERNOR] Paused $($worker.name)"
        if ($worker.pid) {
            try { [System.Diagnostics.Process]::GetProcessById($worker.pid).Suspend() } catch {}
        }
    }
}
function Resume-Worker([hashtable]$worker) {
    if ($worker.paused) {
        $worker.paused = $false
        $worker.resumedAt = [datetime]::UtcNow.ToString('o')
        Write-Host "[GOVERNOR] Resumed $($worker.name)"
        if ($worker.pid) {
            try { [System.Diagnostics.Process]::GetProcessById($worker.pid).Resume() } catch {}
        }
    }
}

$cfg = Load-Config
if (-not (Test-Path $GovernConfig)) { Save-Config $cfg }
Write-Host "[GOVERNOR] Thresholds: CPU ${CpuThreshold}%, MEM ${MemThreshold}%"
while ($true) {
    $cpu = Get-SystemCpu
    $mem = Get-SystemMemory
    $throttle = ($cpu -gt $CpuThreshold) -or ($mem -gt $MemThreshold)
    $cfg = Load-Config
    foreach ($w in $cfg.workers) {
        if ($throttle) { Pause-Worker $w } else { Resume-Worker $w }
    }
    Save-Config $cfg
    Start-Sleep -Seconds $PollSeconds
}
