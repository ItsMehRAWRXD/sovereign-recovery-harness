Write-Host "`n[HEALTH] Compiling framework health metrics..." -ForegroundColor Cyan

$HistoryDirectory = "C:\RawrXD\Backups"
$ExportCsv = $true

if (-not (Test-Path $HistoryDirectory)) {
    Write-Warning "Backup repository not found."
    return
}

$LogFiles = Get-ChildItem -Path $HistoryDirectory -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue
$TotalRecords = $LogFiles.Count

if ($TotalRecords -eq 0) {
    Write-Host "[HEALTH] No analytical records found." -ForegroundColor Yellow
    return
}

$SwarmRoot = "C:\RawrXD\SwarmTest"
$SwarmRecords = @()
if (Test-Path $SwarmRoot) {
    $CsvFiles = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
    foreach ($File in $CsvFiles) {
        try { $SwarmRecords += Import-Csv -Path $File.FullName } catch {}
    }
}

$TotalSwarm = $SwarmRecords.Count
$TotalStable = ($SwarmRecords | Where-Object { $_.Status -eq "STABLE" }).Count
$TotalHealed = ($SwarmRecords | Where-Object { $_.SourceTruncated -eq "True" -or $_.SourceTruncated -eq $true }).Count

$SuccessRate = if ($TotalSwarm -gt 0) { [Math]::Round((($TotalStable / $TotalSwarm) * 100), 2) } else { 100 }
$MutationRatio = if ($TotalSwarm -gt 0) { [Math]::Round((($TotalHealed / $TotalSwarm) * 100), 2) } else { 0 }

Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "             SOVEREIGN PLATFORM DIAGNOSTIC & OPERATIONAL HEALTH REPORT" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Total Telemetry Passes Analyzed : $TotalSwarm"
Write-Host "  Stable Script Runtime Packages   : $TotalStable" -ForegroundColor Green
Write-Host "  Proactive Script Transformations : $TotalHealed (Healed)" -ForegroundColor Yellow
Write-Host "  Framework Ingestion Success Rate  : $SuccessRate %" -ForegroundColor $(if ($SuccessRate -gt 95) { "Green" } else { "Yellow" })
Write-Host "  Healed Structural Delta Ratio     : $MutationRatio %"
Write-Host "  Disk Archive Footprint           : $TotalRecords files"
Write-Host "==============================================================================" -ForegroundColor DarkGray

$Report = [PSCustomObject]@{
    ReportTimestampUtc   = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss")
    TotalTracesAudited   = $TotalSwarm
    SuccessExecutionRate = "${SuccessRate}%"
    TotalHealedScripts   = $TotalHealed
    SystemStabilityIndex = if ($SuccessRate -gt 95) { "EXCELLENT" } else { "DEGRADED" }
}

if ($ExportCsv) {
    $CsvPath = "C:\RawrXD\sovereign_health_matrix.csv"
    try {
        $Report | Export-Csv -Path $CsvPath -NoTypeInformation -Force -Encoding utf8
        Write-Host "[HEALTH] Matrix written to: $CsvPath" -ForegroundColor Green
    } catch {
        Write-Host "  [EXPORT_ERROR] Failed: $_" -ForegroundColor Red
    }
}

return $Report