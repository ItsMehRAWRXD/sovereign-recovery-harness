# ==============================================================================
# SECTION 40: SOVEREIGN ALERT ENGINE - THRESHOLD MONITOR & NOTIFICATION SINK
# ==============================================================================
param(
    [int]$CheckIntervalSeconds = 10,
    [int]$MaxPendingThreshold = 50,
    [int]$MinArchiveThreshold = 1,
    [string]$AlertLogPath = "C:\RawrXD\sovereign_alerts.log"
)

function Test-ClusterThresholds {
    $SwarmRoot = "C:\RawrXD\SwarmTest"
    $Alerts = @()

    if (-not (Test-Path $SwarmRoot)) {
        $Alerts += "[ALERT] Swarm root not found at $SwarmRoot"
        return $Alerts
    }

    foreach ($NodeDir in (Get-ChildItem $SwarmRoot -Directory -ErrorAction SilentlyContinue)) {
        $NodeName = $NodeDir.Name
        $BackupPath = Join-Path $NodeDir.FullName "Backups"
        $InboundPath = Join-Path $NodeDir.FullName "InboundStream"

        $ArchiveCount = if (Test-Path $BackupPath) { (Get-ChildItem $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count } else { 0 }
        $PendingCount = if (Test-Path $InboundPath) { (Get-ChildItem $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count } else { 0 }

        if ($PendingCount -gt $MaxPendingThreshold) {
            $Alerts += "[ALERT] $NodeName pending backlog exceeded: $PendingCount > $MaxPendingThreshold"
        }
        if ($ArchiveCount -lt $MinArchiveThreshold) {
            $Alerts += "[WARN] $NodeName has no processed archives: $ArchiveCount < $MinArchiveThreshold"
        }
    }

    return $Alerts
}

function Write-Alert {
    param([string[]]$AlertMessages)
    $Timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    foreach ($Msg in $AlertMessages) {
        $Line = "[$Timestamp] $Msg"
        Write-Host $Line -ForegroundColor $(if ($Msg -like "*ALERT*") { "Red" } else { "Yellow" })
        Add-Content -Path $AlertLogPath -Value $Line -Encoding utf8 -ErrorAction SilentlyContinue
    }
}

Write-Host "[ALERT_ENGINE] Monitoring cluster thresholds (interval: $CheckIntervalSeconds s)" -ForegroundColor Cyan

while ($true) {
    $Alerts = Test-ClusterThresholds
    if ($Alerts.Count -gt 0) {
        Write-Alert -AlertMessages $Alerts
    }
    Start-Sleep -Seconds $CheckIntervalSeconds
}