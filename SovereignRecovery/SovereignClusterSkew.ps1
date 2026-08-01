# ==============================================================================
# SECTION 27: MULTI-TENANT CLUSTER VARIANCE & BALANCING SKEW ANALYTICS
# ==============================================================================
function Get-SovereignClusterSkew {
    [CmdletBinding()]
    param(
        [string]$SwarmRoot = "C:\RawrXD\SwarmTest"
    )

    Write-Host "`n[SKEW_ENGINE] Analyzing cluster balance across swarm topologies..." -ForegroundColor Cyan

    if (-not (Test-Path $SwarmRoot)) {
        Write-Warning "Swarm root path not active. Run node load verification passes first."
        return
    }

    $NodeMatrixLogs = Get-ChildItem -Path $SwarmRoot -Filter "sovereign_health_matrix.csv" -Recurse
    $CompiledMetrics = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($LogFile in $NodeMatrixLogs) {
        try {
            $NodeData = Import-Csv -Path $LogFile.FullName -ErrorAction Stop
            $NodeName = Split-Path (Split-Path $LogFile.FullName -Parent) -Leaf
            $TotalNodeCount = $NodeData.Count
            $HealedCount = ($NodeData | Where-Object { $_.SourceTruncated -eq "True" -or $_.SourceTruncated -eq $true }).Count
            $CompiledMetrics.Add([PSCustomObject]@{
                Node = $NodeName
                TotalProcessed = $TotalNodeCount
                HealedCount = $HealedCount
            })
        } catch {}
    }

    if ($CompiledMetrics.Count -eq 0) {
        Write-Host "[SKEW_ENGINE] Ledger pool clear. Nodes have not processed incoming telemetry records yet." -ForegroundColor Yellow
        return
    }

    $CountsArray = $CompiledMetrics.TotalProcessed
    $AverageLoad = 0
    foreach ($Count in $CountsArray) { $AverageLoad += $Count }
    $AverageLoad = $AverageLoad / $CompiledMetrics.Count

    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "               SOVEREIGN INFRASTRUCTURE CLUSTER DISTRIBUTION MATRIX           " -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray

    foreach ($Metric in $CompiledMetrics) {
        $Variance = $Metric.TotalProcessed - $AverageLoad
        $SkewMarker = if ([Math]::Abs($Variance) -gt ($AverageLoad * 0.15)) { "SKEWED" } else { "BALANCED" }
        $Color = if ($SkewMarker -eq "BALANCED") { "Green" } else { "Yellow" }
        Write-Host "  * Node ID: $($Metric.Node) | Handled: $($Metric.TotalProcessed) items | Healed: $($Metric.HealedCount) | State: $SkewMarker (Delta: $Variance)" -ForegroundColor $Color
    }

    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "[SKEW_ENGINE] Cluster balance audit pass complete." -ForegroundColor Green
}

Get-SovereignClusterSkew