param(
    [string]$SwarmRoot = "C:\RawrXD\SwarmTest"
)

Write-Host "`n[SKEW_ENGINE] Analyzing cluster balance..." -ForegroundColor Cyan

if (-not (Test-Path $SwarmRoot)) {
    Write-Warning "Swarm root not active."
    return
}

$NodeLogs = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
$Metrics = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($LogFile in $NodeLogs) {
    try {
        $NodeData = Import-Csv -Path $LogFile.FullName -ErrorAction Stop
        $NodeName = Split-Path (Split-Path $LogFile.FullName -Parent) -Leaf
        $Total = $NodeData.Count
        $Healed = ($NodeData | Where-Object { $_.SourceTruncated -eq "True" -or $_.SourceTruncated -eq $true }).Count
        $Metrics.Add([PSCustomObject]@{
            Node           = $NodeName
            TotalProcessed = $Total
            HealedCount    = $Healed
        })
    } catch {}
}

if ($Metrics.Count -eq 0) {
    Write-Host "[SKEW_ENGINE] No records found." -ForegroundColor Yellow
    return
}

$Avg = 0
foreach ($M in $Metrics) { $Avg += $M.TotalProcessed }
$Avg = $Avg / $Metrics.Count

Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "               SOVEREIGN CLUSTER DISTRIBUTION MATRIX" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray

foreach ($M in $Metrics) {
    $Variance = $M.TotalProcessed - $Avg
    $Skew = if ([Math]::Abs($Variance) -gt ($Avg * 0.15)) { "SKEWED" } else { "BALANCED" }
    $Color = if ($Skew -eq "BALANCED") { "Green" } else { "Yellow" }
    Write-Host "  Node: $($M.Node) | Handled: $($M.TotalProcessed) | Healed: $($M.HealedCount) | $Skew (Delta: $Variance)" -ForegroundColor $Color
}

Write-Host "==============================================================================" -ForegroundColor DarkGray