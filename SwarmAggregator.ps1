$SwarmRoot = "C:\RawrXD\SwarmTest"
$OutReport = "C:\RawrXD\swarm_aggregated_report.csv"

if (!(Test-Path $SwarmRoot)) {
    Write-Host "[AGGREGATOR] No CSV reports found. Swarm root empty." -ForegroundColor Yellow
    return
}

$CsvFiles = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
if ($CsvFiles.Count -eq 0) {
    Write-Host "[AGGREGATOR] No CSV reports found." -ForegroundColor Yellow
    return
}

$Compiled = [System.Collections.Generic.List[PSCustomObject]]::new()
foreach ($File in $CsvFiles) {
    try {
        $Data = Import-Csv -Path $File.FullName
        foreach ($Row in $Data) {
            $Compiled.Add([PSCustomObject]@{
                Node            = $Row.Node
                TimestampUtc    = $Row.TimestampUtc
                SourceTruncated = $Row.SourceTruncated
                Status          = $Row.Status
            })
        }
    } catch {}
}

if ($Compiled.Count -gt 0) {
    $Compiled | Export-Csv -Path $OutReport -NoTypeInformation -Force -Encoding utf8
    Write-Host "[SUCCESS] Consolidated cluster metrics: $OutReport" -ForegroundColor Green
    Write-Host "  Total Records: $($Compiled.Count)"
    $Stable = ($Compiled | Where-Object { $_.Status -eq "STABLE" }).Count
    $Healed = ($Compiled | Where-Object { $_.SourceTruncated -eq "True" }).Count
    Write-Host "  Stable: $Stable | Healed: $Healed"
} else {
    Write-Host "[AGGREGATOR] Zero records resolved." -ForegroundColor Yellow
}