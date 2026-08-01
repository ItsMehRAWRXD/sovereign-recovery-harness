param([int]$IntervalSeconds = 30)

Write-Host "[DAEMON] Controller started (interval: $IntervalSeconds sec)" -ForegroundColor Cyan

$SwarmRoot = "C:\RawrXD\SwarmTest"
$Nodes = @("NODE-01", "NODE-02", "NODE-03")

while ($true) {
    Clear-Host
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "         SOVEREIGN CONTROLLER - SWARM HEALTH DASHBOARD" -ForegroundColor Cyan
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "[Last Check: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')]"

    $TotalArchives = 0
    $TotalPending = 0
    $OnlineNodes = 0

    foreach ($Node in $Nodes) {
        $NodeDir = Join-Path $SwarmRoot $Node
        $BackupPath = Join-Path $NodeDir "Backups"
        $InboundPath = Join-Path $NodeDir "InboundStream"

        $Archives = 0
        $Pending = 0

        if (Test-Path $BackupPath) {
            $Archives = (Get-ChildItem -Path $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count
        }
        if (Test-Path $InboundPath) {
            $Pending = (Get-ChildItem -Path $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count
        }

        $Status = if ($Archives -gt 0 -or $Pending -ge 0) { "ONLINE" } else { "OFFLINE" }
        if ($Status -eq "ONLINE") { $OnlineNodes++ }

        $TotalArchives += $Archives
        $TotalPending += $Pending

        Write-Host "  $Node  |  Status: $Status"
        Write-Host "    |- Archives: $Archives"
        Write-Host "    |- Pending: $Pending"
    }

    Write-Host ""
    Write-Host "---- SUMMARY ----"
    Write-Host "  Total Archives : $TotalArchives"
    Write-Host "  Total Pending  : $TotalPending"
    Write-Host "  Online Nodes   : $OnlineNodes / $($Nodes.Count)"

    Start-Sleep -Seconds $IntervalSeconds
}