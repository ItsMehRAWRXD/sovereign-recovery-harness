# ==============================================================================
# SECTION 44: SOVEREIGN METRICS COLLECTOR - TIME-SERIES DATA AGGREGATOR
# ==============================================================================
param(
    [string]$MetricsPath = "C:\RawrXD\sovereign_metrics.jsonl",
    [int]$CollectionIntervalSeconds = 60
)

function Get-ClusterMetrics {
    $SwarmRoot = "C:\RawrXD\SwarmTest"
    $Metrics = [PSCustomObject]@{
        Timestamp = (Get-Date).ToUniversalTime().ToString("o")
        TotalArchives = 0
        TotalPending = 0
        NodeCount = 0
        Nodes = @()
    }

    if (Test-Path $SwarmRoot) {
        $NodeDirs = Get-ChildItem $SwarmRoot -Directory -ErrorAction SilentlyContinue
        $Metrics.NodeCount = $NodeDirs.Count

        foreach ($NodeDir in $NodeDirs) {
            $BackupPath = Join-Path $NodeDir.FullName "Backups"
            $InboundPath = Join-Path $NodeDir.FullName "InboundStream"
            $Archives = if (Test-Path $BackupPath) { (Get-ChildItem $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count } else { 0 }
            $Pending = if (Test-Path $InboundPath) { (Get-ChildItem $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count } else { 0 }
            $Metrics.TotalArchives += $Archives
            $Metrics.TotalPending += $Pending
            $Metrics.Nodes += [PSCustomObject]@{ Name = $NodeDir.Name; Archives = $Archives; Pending = $Pending }
        }
    }

    return $Metrics
}

function Write-MetricPoint {
    param([string]$Path)
    $Point = Get-ClusterMetrics
    $JsonLine = $Point | ConvertTo-Json -Compress -Depth 3
    Add-Content -Path $Path -Value $JsonLine -Encoding utf8 -ErrorAction SilentlyContinue
}

function Get-MetricsHistory {
    param(
        [string]$Path = "C:\RawrXD\sovereign_metrics.jsonl",
        [int]$LastN = 100
    )

    if (-not (Test-Path $Path)) { return @() }
    $Lines = Get-Content -Path $Path -Tail $LastN -ErrorAction SilentlyContinue
    $History = @()
    foreach ($Line in $Lines) {
        try { $History += ConvertFrom-Json $Line } catch {}
    }
    return $History
}

function Show-MetricsTrend {
    param([string]$Path = "C:\RawrXD\sovereign_metrics.jsonl", [int]$Points = 20)

    $History = Get-MetricsHistory -Path $Path -LastN $Points
    if ($History.Count -eq 0) {
        Write-Host "[METRICS] No historical data points found." -ForegroundColor Yellow
        return
    }

    Write-Host "`n==============================================================================" -ForegroundColor DarkGray
    Write-Host "              SOVEREIGN METRICS TIME-SERIES TREND (Last $($History.Count) points)" -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "  Timestamp                    Archives  Pending  Nodes"
    Write-Host "  ---------------------------  --------  -------  -----"

    foreach ($Point in $History) {
        $Ts = $Point.Timestamp
        Write-Host ("  {0,-27}  {1,8}  {2,7}  {3,5}" -f $Ts, $Point.TotalArchives, $Point.TotalPending, $Point.NodeCount)
    }
    Write-Host "==============================================================================" -ForegroundColor DarkGray
}

if ($MyInvocation.InvocationName -ne '.') {
    Write-Host "[METRICS_COLLECTOR] Collecting metrics every $CollectionIntervalSeconds seconds to $MetricsPath" -ForegroundColor Cyan
    while ($true) {
        Write-MetricPoint -Path $MetricsPath
        Start-Sleep -Seconds $CollectionIntervalSeconds
    }
}