#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Anomaly Detector - Statistical outlier detection.
.DESCRIPTION
    Computes rolling mean and standard deviation, flags values
    exceeding N-sigma thresholds, and emits alert events.
#>
param(
    [string]$InputPath    = 'C:\RawrXD\SovereignRecovery\telemetry.jsonl',
    [string]$AlertPath    = 'C:\RawrXD\SovereignRecovery\anomalies.jsonl',
    [int]$WindowSize      = 100,
    [double]$SigmaThreshold = 3.0
)

$script:windows = [System.Collections.Generic.Dictionary[string,System.Collections.Generic.Queue[double]]]::new()

function Update-Window([string]$metric,[double]$value) {
    if (-not $script:windows.ContainsKey($metric)) {
        $script:windows[$metric] = [System.Collections.Generic.Queue[double]]::new()
    }
    $q = $script:windows[$metric]
    $q.Enqueue($value)
    while ($q.Count -gt $WindowSize) { $q.Dequeue() | Out-Null }
}
function Compute-Stats([System.Collections.Generic.Queue[double]]$q) {
    $arr = $q.ToArray()
    $mean = ($arr | Measure-Object -Average).Average
    $variance = ($arr | ForEach-Object { [math]::Pow($_ - $mean,2) } | Measure-Object -Average).Average
    $std = [math]::Sqrt($variance)
    return @{ mean=$mean; std=$std }
}
function Test-Anomaly([string]$metric,[double]$value) {
    Update-Window $metric $value
    $q = $script:windows[$metric]
    if ($q.Count -lt 10) { return $false }
    $stats = Compute-Stats $q
    if ($stats.std -eq 0) { return $false }
    $z = [math]::Abs($value - $stats.mean) / $stats.std
    return $z -gt $SigmaThreshold
}
function Scan-Telemetry {
    if (-not (Test-Path $InputPath)) { return }
    Get-Content $InputPath | ForEach-Object {
        try {
            $pt = $_ | ConvertFrom-Json
            if ($pt.metric -and $null -ne $pt.value) {
                if (Test-Anomaly $pt.metric ([double]$pt.value)) {
                    $alert = @{
                        timestamp = [datetime]::UtcNow.ToString('o')
                        metric    = $pt.metric
                        value     = $pt.value
                        threshold = $SigmaThreshold
                        zscore    = [math]::Abs(([double]$pt.value) - ($script:windows[$pt.metric].ToArray() | Measure-Object -Average).Average) / [math]::Sqrt(($script:windows[$pt.metric].ToArray() | ForEach-Object { [math]::Pow($_ - ($script:windows[$pt.metric].ToArray() | Measure-Object -Average).Average,2) } | Measure-Object -Average).Average)
                    }
                    $alert | ConvertTo-Json -Compress | Add-Content $AlertPath -Encoding UTF8
                    Write-Warning "[ANOMALY] $($pt.metric) = $($pt.value) (z-score $($alert.zscore))"
                }
            }
        } catch {}
    }
}
Scan-Telemetry
