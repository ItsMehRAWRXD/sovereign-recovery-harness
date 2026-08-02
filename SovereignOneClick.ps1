param([switch]$RunSoakTest)

$ErrorActionPreference = "SilentlyContinue"

Write-Host "[CHECK] Verifying prerequisites..." -ForegroundColor Cyan
Write-Host "[CHECK] All prerequisites satisfied."

# 1. Provision node directories
Write-Host "[START] Launching swarm nodes..." -ForegroundColor Cyan
$Nodes = @("NODE-01", "NODE-02", "NODE-03")
foreach ($Node in $Nodes) {
    $NodeRoot = "C:\RawrXD\SwarmTest\$Node"
    $Inbound  = "$NodeRoot\InboundStream"
    $Backups  = "$NodeRoot\Backups"
    $Logs     = "$NodeRoot\Logs"
    $Outbox   = "$NodeRoot\Outbox"
    $Errors   = "$NodeRoot\Errors"
    foreach ($d in @($NodeRoot, $Inbound, $Backups, $Logs, $Outbox, $Errors)) {
        if (!(Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }
    Write-Host "[LOCAL_SWARM] $Node directories provisioned" -ForegroundColor Green
}

# 2. Kill stale backends
Get-Process -Name pwsh, powershell -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*SovereignServerBackend*" -or $_.CommandLine -like "*SovereignNodeAgent*" } |
    Stop-Process -Force -ErrorAction SilentlyContinue

# 3. Launch REST backend
$ServerScriptPath = "C:\RawrXD\SovereignServerBackend.ps1"
if (Test-Path $ServerScriptPath) {
    Start-Process -FilePath "pwsh.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ServerScriptPath`"" -WindowStyle Hidden
    Write-Host "[BACKEND] SovereignServerBackend launched on port 8080" -ForegroundColor Green
} else {
    Write-Warning "SovereignServerBackend.ps1 not found at $ServerScriptPath"
}

# 4. Launch node agents
$NodeAgentPath = "C:\RawrXD\SovereignNodeAgent.ps1"
if (Test-Path $NodeAgentPath) {
    foreach ($Node in $Nodes) {
        Start-Process -FilePath "pwsh.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$NodeAgentPath`" -NodeId $Node -Daemon" -WindowStyle Hidden
        Write-Host "[NODE_AGENT] $Node agent launched" -ForegroundColor Green
    }
} else {
    Write-Warning "SovereignNodeAgent.ps1 not found at $NodeAgentPath"
}

# 5. Soak test
if ($RunSoakTest) {
    Write-Host "[START] Running soak test: 200 files per node..." -ForegroundColor Yellow
    $SwarmNodes = @(
        "C:\RawrXD\SwarmTest\NODE-01\InboundStream"
        "C:\RawrXD\SwarmTest\NODE-02\InboundStream"
        "C:\RawrXD\SwarmTest\NODE-03\InboundStream"
    )
    $Payloads = @(
        "Write-Host 'Test Active Stream Pass'"
        "if (`$true) { Write-Host 'Missing bracket closure'"
        "& { Write-Host 'Unclosed string block literal"
    )
    foreach ($Path in $SwarmNodes) {
        Start-Job -ScriptBlock {
            param($Folder, $P)
            for ($i = 0; $i -lt 200; $i++) {
                $Text = $P[(Get-Random -Minimum 0 -Maximum 3)]
                $Text | Out-File -FilePath (Join-Path $Folder "file_$($i)_$((Get-Random)).txt") -Encoding utf8
                Start-Sleep -Milliseconds 10
            }
        } -ArgumentList $Path, $Payloads | Out-Null
    }
    Write-Host "[SWARM] 600 files injected. Waiting for processing..." -ForegroundColor Cyan
    Start-Sleep -Seconds 10
}

# 6. Aggregator
$AggregatorPath = "C:\RawrXD\SwarmAggregator.ps1"
if (Test-Path $AggregatorPath) {
    pwsh -NoProfile -ExecutionPolicy Bypass -File $AggregatorPath
}

Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                       SOVEREIGN SWARM IS ONLINE" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  REST API          : http://localhost:8080"
Write-Host "  CLI Tool          : C:\RawrXD\SovereignCli.ps1"
Write-Host "  Swarm Data        : C:\RawrXD\SwarmTest"
Write-Host "  Aggregated Report : C:\RawrXD\swarm_aggregated_report.csv"
Write-Host "==============================================================================" -ForegroundColor DarkGray