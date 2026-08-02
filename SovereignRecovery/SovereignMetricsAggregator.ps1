#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Metrics Aggregator - Time-series rollup and downsampling.
.DESCRIPTION
    Reads raw telemetry JSONL, computes aggregates (avg/min/max/sum)
    over configurable windows, and writes rolled-up series.
#>
param(
    [string]$InputPath  = 'C:\RawrXD\SovereignRecovery\telemetry.jsonl',
    [string]$OutputPath = 'C:\RawrXD\SovereignRecovery\metrics_rollup.jsonl',
    [int]$WindowMinutes = 5
)

function Load-Points([string]$metricName,[datetime]$since) {
    if (-not (Test-Path $InputPath)) { return @() }
    Get-Content $InputPath | ForEach-Object {
        try {
            $pt = $_ | ConvertFrom-Json
            if ($pt.metric -eq $metricName -and [datetime]::Parse($pt.timestamp) -ge $since) {
                $pt
            }
        } catch {}
    }
}
function Rollup-Metric([string]$metricName,[array]$points) {
    if ($points.Count -eq 0) { return $null }
    $vals = $points | ForEach-Object { $_.value }
    return @{
        metric    = $metricName
        windowStart = $points[0].timestamp
        windowEnd   = $points[-1].timestamp
        count       = $points.Count
        avg         = ($vals | Measure-Object -Average).Average
        min         = ($vals | Measure-Object -Minimum).Minimum
        max         = ($vals | Measure-Object -Maximum).Maximum
        sum         = ($vals | Measure-Object -Sum).Sum
    }
}
function Run-Rollup {
    $cutoff = [datetime]::UtcNow.AddMinutes(-$WindowMinutes)
    $metrics = @('cpu_percent','memory_percent','disk_io_mbps','network_mbps')
    foreach ($m in $metrics) {
        $pts = Load-Points $m $cutoff
        $rollup = Rollup-Metric $m $pts
        if ($rollup) {
            $rollup | ConvertTo-Json -Compress | Add-Content $OutputPath -Encoding UTF8
        }
    }
    Write-Host "[AGGREGATOR] Rollup completed at $([datetime]::UtcNow.ToString('o'))"
}
Run-Rollup
