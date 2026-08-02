#Requires -Version 5.1
# SovereignLogAnalyzer.ps1 — Parse telemetry CSV and generate insights
param(
    [string]$TelemetryPath = "C:\RawrXD\SwarmTest\NODE-01\Logs\telemetry.csv",
    [string]$OutputPath = "C:\RawrXD\log_analysis.json",
    [int]$TopErrors = 10
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $TelemetryPath)) {
    Write-Warning "Telemetry file not found: $TelemetryPath"
    return
}

$Data = Import-Csv -Path $TelemetryPath
if ($Data.Count -eq 0) {
    Write-Warning "Telemetry file is empty."
    return
}

$Total = $Data.Count
$SuccessCount = ($Data | Where-Object { $_.Success -eq "True" }).Count
$FailCount = ($Data | Where-Object { $_.Success -eq "False" }).Count
$SuccessRate = if ($Total -gt 0) { [math]::Round(($SuccessCount / $Total) * 100, 2) } else { 0 }

$AvgLatency = ($Data | Where-Object { $_.LatencyMs -match '^[\d\.]+$' } | ForEach-Object { [double]$_.LatencyMs } | Measure-Object -Average).Average
$MaxLatency = ($Data | Where-Object { $_.LatencyMs -match '^[\d\.]+$' } | ForEach-Object { [double]$_.LatencyMs } | Measure-Object -Maximum).Maximum
$MinLatency = ($Data | Where-Object { $_.LatencyMs -match '^[\d\.]+$' } | ForEach-Object { [double]$_.LatencyMs } | Measure-Object -Minimum).Minimum

$Actions = $Data | Group-Object -Property Action | Sort-Object Count -Descending
$Errors = $Data | Where-Object { $_.Error -and $_.Error -ne "" } | Group-Object -Property Error | Sort-Object Count -Descending | Select-Object -First $TopErrors

$Hourly = $Data | ForEach-Object {
    $ts = [DateTime]::Parse($_.Timestamp)
    [PSCustomObject]@{ Hour = $ts.ToString("yyyy-MM-dd HH:00"); Success = $_.Success }
} | Group-Object -Property Hour | ForEach-Object {
    $h = $_.Group
    $s = ($h | Where-Object { $_.Success -eq "True" }).Count
    $f = ($h | Where-Object { $_.Success -eq "False" }).Count
    [PSCustomObject]@{ Hour = $_.Name; Total = $h.Count; Success = $s; Fail = $f }
}

$Report = [PSCustomObject]@{
    GeneratedAt = (Get-Date -Format "o")
    SourceFile = $TelemetryPath
    Summary = [PSCustomObject]@{
        TotalRecords = $Total
        SuccessCount = $SuccessCount
        FailCount = $FailCount
        SuccessRatePercent = $SuccessRate
        AvgLatencyMs = [math]::Round($AvgLatency, 2)
        MaxLatencyMs = [math]::Round($MaxLatency, 2)
        MinLatencyMs = [math]::Round($MinLatency, 2)
    }
    Actions = $Actions | ForEach-Object { [PSCustomObject]@{ Action = $_.Name; Count = $_.Count } }
    TopErrors = $Errors | ForEach-Object { [PSCustomObject]@{ Error = $_.Name; Count = $_.Count } }
    HourlyTrend = $Hourly
}

$Report | ConvertTo-Json -Depth 5 | Out-File -FilePath $OutputPath -Encoding utf8 -Force

Write-Host "`n=== Log Analysis Report ===" -ForegroundColor Cyan
Write-Host "Source: $TelemetryPath" -ForegroundColor Gray
Write-Host "Records: $Total | Success: $SuccessCount | Fail: $FailCount | Rate: ${SuccessRate}%" -ForegroundColor $(if ($SuccessRate -ge 95) { "Green" } else { "Yellow" })
Write-Host "Latency: Avg=$([math]::Round($AvgLatency,2))ms Max=$([math]::Round($MaxLatency,2))ms Min=$([math]::Round($MinLatency,2))ms" -ForegroundColor Gray
Write-Host "`nTop Actions:" -ForegroundColor Yellow
$Actions | Select-Object -First 5 | ForEach-Object { Write-Host "  $($_.Name): $($_.Count)" -ForegroundColor Gray }
Write-Host "`nTop Errors:" -ForegroundColor Red
$Errors | ForEach-Object { Write-Host "  $($_.Name): $($_.Count)" -ForegroundColor Gray }
Write-Host "`nReport saved: $OutputPath" -ForegroundColor Green
