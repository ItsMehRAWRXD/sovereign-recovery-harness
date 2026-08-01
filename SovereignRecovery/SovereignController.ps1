# ==============================================================================
# SECTION 20: SOVEREIGN CONTROLLER - SWARM HEALTH DASHBOARD
# ==============================================================================
param(
    [switch]$Daemon,
    [int]$IntervalSeconds = 30
)

$SwarmRoot = "C:\RawrXD\SwarmTest"

function Get-NodeStatus {
    param([string]$NodeName)
    $NodeDir = Join-Path $SwarmRoot $NodeName
    $BackupPath = Join-Path $NodeDir "Backups"
    $InboundPath = Join-Path $NodeDir "InboundStream"
    $Archives = if (Test-Path $BackupPath) { (Get-ChildItem -Path $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count } else { 0 }
    $Pending = if (Test-Path $InboundPath) { (Get-ChildItem -Path $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count } else { 0 }
    $Status = if ($Archives -gt 0 -or $Pending -eq 0) { "ONLINE" } else { "WAITING" }
    return [PSCustomObject]@{ Node = $NodeName; Status = $Status; Archives = $Archives; Pending = $Pending }
}

function Show-Dashboard {
    Clear-Host
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "         SOVEREIGN CONTROLLER - SWARM HEALTH DASHBOARD         " -ForegroundColor Cyan
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "[Last Check: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')]"
    $TotalArchives = 0
    $TotalPending = 0
    $OnlineNodes = 0
    foreach ($NodeName in @("NODE-01","NODE-02","NODE-03")) {
        $Status = Get-NodeStatus -NodeName $NodeName
        Write-Host "  $($Status.Node)  |  Status: $($Status.Status)" -ForegroundColor $(if ($Status.Status -eq "ONLINE") {"Green"} else {"Yellow"})
        Write-Host "    |- Archives: $($Status.Archives)"
        Write-Host "    |- Pending:  $($Status.Pending)"
        $TotalArchives += $Status.Archives
        $TotalPending += $Status.Pending
        if ($Status.Status -eq "ONLINE") { $OnlineNodes++ }
    }
    Write-Host "`n---- SUMMARY ----"
    Write-Host "  Total Archives : $TotalArchives"
    Write-Host "  Total Pending  : $TotalPending"
    Write-Host "  Online Nodes    : $OnlineNodes / 3"
    Write-Host "`nCommands: (R)estart node | (S)top node | (A)ll restart | (Q)uit"
}

if ($Daemon) {
    Write-Host "[INFO] Daemon mode started (interval: $IntervalSeconds sec)" -ForegroundColor Cyan
    while ($true) {
        Show-Dashboard
        Start-Sleep -Seconds $IntervalSeconds
    }
} else {
    Show-Dashboard
}