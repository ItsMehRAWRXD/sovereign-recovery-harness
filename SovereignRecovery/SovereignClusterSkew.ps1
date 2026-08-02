#Requires -Version 7.0
function Measure-ClusterSkew {
    param([hashtable]$NodeMetrics)
    $values = $NodeMetrics.Values | ForEach-Object { $_ }
    $count = $values.Count
    if ($count -eq 0) { return @{ skew = 0; mean = 0; stddev = 0 } }
    $mean = ($values | Measure-Object -Average).Average
    $variance = ($values | ForEach-Object { [math]::Pow($_ - $mean, 2) } | Measure-Object -Average).Average
    $stddev = [math]::Sqrt($variance)
    $skew = if ($stddev -gt 0) { ($values | ForEach-Object { [math]::Pow(($_ - $mean) / $stddev, 3) } | Measure-Object -Average).Average } else { 0 }
    return @{
        mean = $mean
        stddev = $stddev
        skew = $skew
        count = $count
        max = ($values | Measure-Object -Maximum).Maximum
        min = ($values | Measure-Object -Minimum).Minimum
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
}

function Test-SkewThreshold {
    param([hashtable]$SkewReport, [double]$Threshold = 1.5)
    return [math]::Abs($SkewReport.skew) -gt $Threshold
}
