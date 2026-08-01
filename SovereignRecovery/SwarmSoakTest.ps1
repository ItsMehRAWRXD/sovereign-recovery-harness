# ==============================================================================
# SECTION 34: SOVEREIGN SWARM SOAK TEST - END-TO-END VERIFICATION
# ==============================================================================
param(
    [int]$FilesPerNode = 200,
    [string]$SwarmRoot = "C:\RawrXD\SwarmTest"
)

Write-Host "`n[SOAK_TEST] Starting end-to-end swarm verification..." -ForegroundColor Cyan
Write-Host "[SOAK_TEST] Target: $FilesPerNode files per node across 3 nodes"

$Nodes = @("NODE-01","NODE-02","NODE-03")
$Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

# Inject malformed telemetry files into each node
foreach ($NodeName in $Nodes) {
    $InboundPath = Join-Path $SwarmRoot "$NodeName\InboundStream"
    if (-not (Test-Path $InboundPath)) {
        New-Item -ItemType Directory -Path $InboundPath -Force | Out-Null
    }

    Start-Job -ScriptBlock {
        param($Folder, $Count)
        $Lines = @(
            "Write-Host 'Test Active Stream Pass'"
            "if (`$true) { Write-Host 'Missing bracket closure'"
            "& { Write-Host 'Unclosed string block literal"
            "function Test { param(`$a) { Write-Host `$a }"
            "`$x = 1; if (`$x -gt 0 { Write-Host `$x }"
        )
        $Random = New-Object System.Random
        for ($i = 0; $i -lt $Count; $i++) {
            $Text = $Lines[$Random.Next($Lines.Count)]
            if ($Random.Next(2) -eq 0) { $Text += "'" }
            if ($Random.Next(3) -eq 0) { $Text += "{" }
            $FileName = "soak_$((Get-Date -Format yyyyMMddHHmmssffff))_$i.txt"
            $Text | Out-File -FilePath (Join-Path $Folder $FileName) -Encoding utf8
            Start-Sleep -Milliseconds 10
        }
    } -ArgumentList $InboundPath, $FilesPerNode | Out-Null
}

Write-Host "[SOAK_TEST] Injecting $($FilesPerNode * 3) files across grid lanes..." -ForegroundColor Gray

# Wait for all jobs to complete
Get-Job | Wait-Job | Out-Null
Write-Host "[SOAK_TEST] File injection complete. Waiting for processing convergence..." -ForegroundColor Gray

# Wait for processing to complete
$Timeout = 30
$Elapsed = 0
while ($Elapsed -lt $Timeout) {
    $TotalPending = 0
    foreach ($NodeName in $Nodes) {
        $InboundPath = Join-Path $SwarmRoot "$NodeName\InboundStream"
        $TotalPending += (Get-ChildItem -Path $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count
    }
    if ($TotalPending -eq 0) { break }
    Start-Sleep -Seconds 1
    $Elapsed++
    Write-Host "  [SOAK_TEST] Remaining: $TotalPending" -ForegroundColor Gray
}

$Stopwatch.Stop()

# Collect results
Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                SOVEREIGN SWARM SOAK TEST RESULTS" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray

$TotalArchives = 0
$TotalHealed = 0
foreach ($NodeName in $Nodes) {
    $BackupPath = Join-Path $SwarmRoot "$NodeName\Backups"
    $ArchiveCount = (Get-ChildItem -Path $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count
    $TotalArchives += $ArchiveCount
    Write-Host "  $NodeName : $ArchiveCount archives processed" -ForegroundColor Green
}

Write-Host "-----------------------------------------------------------------------------"
Write-Host "  Total Archives      : $TotalArchives"
Write-Host "  Total Injected      : $($FilesPerNode * 3)"
Write-Host "  Convergence Time    : $([Math]::Round($Stopwatch.Elapsed.TotalSeconds, 2)) seconds"
$SuccessRate = if (($FilesPerNode * 3) -gt 0) { [Math]::Round((($TotalArchives / ($FilesPerNode * 3)) * 100), 2) } else { 0 }
Write-Host "  Success Rate        : $SuccessRate %" -ForegroundColor $(if ($SuccessRate -ge 95) { "Green" } else { "Yellow" })
Write-Host "==============================================================================" -ForegroundColor DarkGray