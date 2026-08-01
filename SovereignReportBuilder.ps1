Write-Host "`n[REPORT_ENGINE] Gathering cross-node telemetry logs..." -ForegroundColor Cyan

$SwarmRoot = "C:\RawrXD\SwarmTest"
$HtmlPath = "C:\RawrXD\SwarmReport.html"

if (!(Test-Path $SwarmRoot)) {
    Write-Warning "Swarm structure not found."
    return
}

$CsvFiles = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
$Records = @()
foreach ($File in $CsvFiles) {
    try { $Records += Import-Csv -Path $File.FullName } catch {}
}

$Total = $Records.Count
if ($Total -eq 0) {
    Write-Host "[REPORT_ENGINE] No active records found." -ForegroundColor Yellow
    return
}

$Healed = ($Records | Where-Object { $_.SourceTruncated -eq "True" -or $_.SourceTruncated -eq $true }).Count
$Stable = ($Records | Where-Object { $_.Status -eq "STABLE" }).Count
$Ratio = [Math]::Round((($Stable / $Total) * 100), 2)

$Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")

$Html = @"
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<title>Sovereign Cluster Report</title>
<style>
body { font-family: 'Segoe UI', sans-serif; background: #0f172a; color: #e2e8f0; margin: 40px; }
.card { background: #1e293b; padding: 24px; border-radius: 12px; border: 1px solid #334155; margin-bottom: 20px; }
h1 { color: #38bdf8; margin-top: 0; }
.grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 20px; }
.metric { font-size: 28px; font-weight: bold; }
.label { font-size: 14px; color: #94a3b8; margin-top: 4px; }
.success { color: #4ade80; }
.warn { color: #fbbf24; }
</style>
</head>
<body>
<div class="card">
<h1>Sovereign Cluster Grid Analysis Dashboard</h1>
<p>Generated: $Timestamp</p>
<div class="grid">
<div><div class="metric">$Total</div><div class="label">Total Streams Audited</div></div>
<div><div class="metric success">$Ratio %</div><div class="label">Cluster Success Index</div></div>
<div><div class="metric warn">$Healed</div><div class="label">Proactive Transformations</div></div>
</div>
</div>
</body>
</html>
"@

$Html | Out-File -FilePath $HtmlPath -Encoding utf8 -Force
Write-Host "[SUCCESS] Dashboard built: $HtmlPath" -ForegroundColor Green