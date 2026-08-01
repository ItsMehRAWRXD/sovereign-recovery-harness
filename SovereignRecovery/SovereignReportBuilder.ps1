# ==============================================================================
# SECTION 25: AUTOMATED VISUAL SUMMARY GENERATION & HTML ANALYTICS DASHBOARD
# ==============================================================================
Write-Host "`n[REPORT_ENGINE] Gathering cross-node telemetry logs..." -ForegroundColor Cyan

$SwarmRoot = "C:\RawrXD\SwarmTest"
$HtmlPath = "C:\RawrXD\SwarmReport.html"

if (-not (Test-Path $SwarmRoot)) {
    Write-Warning "Swarm structure not found. Run simulation pipelines before generating metrics."
    return
}

$CsvFiles = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
$MasterRecords = @()
foreach ($File in $CsvFiles) {
    try { $MasterRecords += Import-Csv -Path $File.FullName } catch {}
}

$TotalProcessed = $MasterRecords.Count
if ($TotalProcessed -eq 0) {
    Write-Host "[REPORT_ENGINE] No active records found inside cluster data stores." -ForegroundColor Yellow
    return
}

$TotalHealed = ($MasterRecords | Where-Object { $_.SourceTruncated -eq "True" -or $_.SourceTruncated -eq $true }).Count
$TotalStable = ($MasterRecords | Where-Object { $_.Status -eq "STABLE" }).Count
$SuccessRatio = [Math]::Round((($TotalStable / $TotalProcessed) * 100), 2)

$HtmlTemplate = @"
<!DOCTYPE html>
<html>
<head>
    <title>Sovereign Cluster Ingestion Report</title>
    <style>
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; background-color: #0f172a; color: #e2e8f0; margin: 40px; }
        .card { background-color: #1e293b; padding: 24px; border-radius: 12px; border: 1px solid #334155; margin-bottom: 20px; }
        h1 { color: #38bdf8; margin-top: 0; }
        .grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 20px; margin-top: 20px; }
        .metric { font-size: 28px; font-weight: bold; color: #f8fafc; }
        .label { font-size: 14px; color: #94a3b8; margin-top: 4px; }
        .success { color: #4ade80; }
    </style>
</head>
<body>
    <div class="card">
        <h1>Sovereign Cluster Grid Analysis Dashboard</h1>
        <p>Operational Verification Report Lifecycle Matrix - Generated at: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</p>
        <div class="grid">
            <div><div class="metric">$TotalProcessed</div><div class="label">Total Streams Audited</div></div>
            <div><div class="metric success">$SuccessRatio %</div><div class="label">Cluster Success Index</div></div>
            <div><div class="metric" style="color: #fbbf24;">$TotalHealed</div><div class="label">Proactive Script Transformations</div></div>
        </div>
    </div>
</body>
</html>
"@

$HtmlTemplate | Out-File -FilePath $HtmlPath -Encoding utf8 -Force
Write-Host "[SUCCESS] Enterprise analytical data dashboard successfully built at: $HtmlPath" -ForegroundColor Green