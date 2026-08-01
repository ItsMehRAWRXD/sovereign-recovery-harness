# ==============================================================================
# SECTION 29: SWARM UNIFIED DATA AGGREGATOR ENGINE
# ==============================================================================
Write-Host "`n[AGGREGATOR] Commencing cross-node telemetry aggregation loop..." -ForegroundColor Cyan

$SwarmRoot = "C:\RawrXD\SwarmTest"
$OutReport = "C:\RawrXD\swarm_aggregated_report.csv"

if (-not (Test-Path $SwarmRoot)) {
    Write-Host "[AGGREGATOR] No CSV reports found. Swarm root empty." -ForegroundColor Yellow
    return
}

$CsvFiles = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
if ($CsvFiles.Count -eq 0) {
    Write-Host "[AGGREGATOR] No CSV reports found." -ForegroundColor Yellow
    return
}

$CompiledData = [System.Collections.Generic.List[PSCustomObject]]::new()
foreach ($File in $CsvFiles) {
    try {
        $Data = Import-Csv -Path $File.FullName
        foreach ($Row in $Data) {
            $CompiledData.Add([PSCustomObject]@{
                Node = $Row.Node
                TimestampUtc = $Row.TimestampUtc
                SourceTruncated = $Row.SourceTruncated
                Status = $Row.Status
            })
        }
    } catch {}
}

if ($CompiledData.Count -gt 0) {
    $CompiledData | Export-Csv -Path $OutReport -NoTypeInformation -Force -Encoding utf8
    Write-Host "[SUCCESS] Consolidated cluster metrics database built: $OutReport" -ForegroundColor Green
} else {
    Write-Host "[AGGREGATOR] Zero database records resolved across active lanes." -ForegroundColor Yellow
}