#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Report Generator + Live Telemetry Ingestion Hub.
.DESCRIPTION
    Dual-mode: (1) Scheduled HTML/PDF report builder from JSONL metrics,
    (2) Live UDP4 beacon collector that ingests RawrZ Payload Builder
    telemetry in real-time, deduplicates, and persists to rolling JSONL.
    Reports auto-embed live beacon analytics with Chart.js visualizations.
.PARAMETER Live
    Start the UDP4 collector on port 9999 and ingest beacons continuously.
.PARAMETER Report
    Generate a one-off HTML report from current JSONL data.
.PARAMETER OutputDir
    Directory for emitted reports and persisted beacon logs.
#>
param(
    [switch]$Live,
    [switch]$Report,
    [string]$OutputDir = 'C:\RawrXD\SovereignRecovery\reports',
    [string]$BeaconLog = 'C:\RawrXD\SovereignRecovery\beacons.jsonl',
    [int]$UdpPort = 9999
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Sockets

# ─── Sovereign Adaptive Anomaly Engine (Welford 3-Sigma) ──────────────
$global:WelfordState = @{ count=0; mean=0.0; m2=0.0; threshold=3.0 }
function Update-Welford($x) {
    $s = $global:WelfordState
    $s.count++
    $delta = $x - $s.mean
    $s.mean += $delta / $s.count
    $delta2 = $x - $s.mean
    $s.m2 += $delta * $delta2
}
function Get-WelfordStats {
    $s = $global:WelfordState
    if ($s.count -lt 2) { return @{ mean=$s.mean; std=0; lower=$s.mean; upper=$s.mean } }
    $variance = $s.m2 / ($s.count - 1)
    $std = [math]::Sqrt($variance)
    return @{ mean=$s.mean; std=$std; lower=($s.mean - $s.threshold*$std); upper=($s.mean + $s.threshold*$std) }
}
function Test-Anomaly($value) {
    $stats = Get-WelfordStats
    if ($value -lt $stats.lower -or $value -gt $stats.upper) {
        return @{ isAnomaly=$true; zScore=(($value - $stats.mean) / [math]::Max($stats.std,0.001)); mean=$stats.mean; std=$stats.std }
    }
    return @{ isAnomaly=$false }
}

# ─── Sovereign Pulse (Bidirectional Command Injection) ────────────────
$global:PulseTargets = [System.Collections.Generic.List[string]]::new()
$global:PulseTargets.Add('127.0.0.1')
function Send-SovereignPulse($command, $payload, $target='127.0.0.1', $port=9998) {
    try {
        $udp = [System.Net.Sockets.UdpClient]::new()
        $msg = @{ cmd=$command; payload=$payload; ts=[datetime]::UtcNow.ToString('o'); src='SovereignReportGenerator' } | ConvertTo-Json -Compress
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($msg)
        $udp.Send($bytes, $bytes.Length, $target, $port) | Out-Null
        $udp.Close()
        Write-Host "[PULSE] Sent '$command' to ${target}:$port" -ForegroundColor Cyan
    } catch {
        Write-Warning "[PULSE] Failed to send to ${target}:$port : $_"
    }
}
function Broadcast-SovereignPulse($command, $payload) {
    foreach ($t in $global:PulseTargets) {
        Send-SovereignPulse $command $payload $t 9998
    }
}

# ─── EON ASM Telemetry Parser ─────────────────────────────────────────
function Parse-EONBuildTelemetry($raw) {
    if ($raw -match 'LAYER:EON_BUILD\|STATUS:(\w+)\|TARGET:(\w+)') {
        return @{ layer='EON_BUILD'; status=$Matches[1]; target=$Matches[2]; raw=$raw }
    }
    if ($raw -match 'LAYER:BUILD_AUDIT\|STATUS:(\w+)') {
        return @{ layer='BUILD_AUDIT'; status=$Matches[1]; raw=$raw }
    }
    if ($raw -match 'LAYER:SECURITY_AUDIT\|STATUS:(\w+)\|ENTROPY:([\d.]+)') {
        return @{ layer='SECURITY_AUDIT'; status=$Matches[1]; entropy=[double]$Matches[2]; raw=$raw }
    }
    return $null
}

# ─── Rolling Log Compression ──────────────────────────────────────────
function Compress-OldBeaconLogs($daysOld=7) {
    $cutoff = (Get-Date).AddDays(-$daysOld)
    $archiveDir = Join-Path (Split-Path $BeaconLog) 'archive'
    if (-not (Test-Path $archiveDir)) { New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null }
    
    $logDir = Split-Path $BeaconLog
    Get-ChildItem -Path $logDir -Filter 'beacons_*.jsonl' -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.LastWriteTime -lt $cutoff) {
            $zipPath = Join-Path $archiveDir ($_.BaseName + '.zip')
            Compress-Archive -Path $_.FullName -DestinationPath $zipPath -Force
            Remove-Item $_.FullName -Force
            Write-Host "[COMPRESS] Archived $($_.Name) to archive/"
        }
    }
}

# ─── Helpers ──────────────────────────────────────────────────────────
function Ensure-Dir {
    if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
}
function Write-BeaconLog($payload) {
    $payload | ConvertTo-Json -Compress | Add-Content -Path $BeaconLog -Encoding UTF8 -ErrorAction SilentlyContinue
}
function Get-SummaryData {
    $health = if (Test-Path 'C:\RawrXD\SovereignRecovery\health.json') { Get-Content 'C:\RawrXD\SovereignRecovery\health.json' -Raw | ConvertFrom-Json } else { @{ overall='UNKNOWN'; checks=@() } }
    $stats = if (Test-Path 'C:\RawrXD\SovereignRecovery\metrics_rollup.jsonl') {
        Get-Content 'C:\RawrXD\SovereignRecovery\metrics_rollup.jsonl' | Select-Object -Last 5 | ForEach-Object { $_ | ConvertFrom-Json }
    } else { @() }
    $alerts = if (Test-Path 'C:\RawrXD\SovereignRecovery\anomalies.jsonl') {
        Get-Content 'C:\RawrXD\SovereignRecovery\anomalies.jsonl' | Select-Object -Last 10 | ForEach-Object { $_ | ConvertFrom-Json }
    } else { @() }
    $beacons = if (Test-Path $BeaconLog) {
        Get-Content $BeaconLog | Select-Object -Last 200 | ForEach-Object { $_ | ConvertFrom-Json }
    } else { @() }
    $updateInfo = if (Test-Path 'C:\RawrXD\SovereignRecovery\.last_update.json') {
        try { Get-Content 'C:\RawrXD\SovereignRecovery\.last_update.json' -Raw | ConvertFrom-Json } catch { $null }
    } else { $null }
    return @{ health=$health; stats=$stats; alerts=$alerts; beacons=$beacons; update=$updateInfo }
}

# ─── Live UDP4 Collector ──────────────────────────────────────────────
function Start-BeaconCollector {
    $udp = [System.Net.Sockets.UdpClient]::new($UdpPort)
    $udp.Client.ReceiveTimeout = 1000
    $endpoint = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, $UdpPort)
    $dupWindow = [System.Collections.Generic.Queue[string]]::new()
    $dupLimit = 500
    $start = Get-Date

    Write-Host "[LIVE] Sovereign Beacon Collector listening on UDP4 :$UdpPort"
    Write-Host "[LIVE] Press Ctrl+C to stop and auto-generate final report"

    try {
        while ($true) {
            try {
                $bytes = $udp.Receive([ref]$endpoint)
                $raw = [System.Text.Encoding]::UTF8.GetString($bytes)
                
                # Try EON ASM raw telemetry first
                $eonTelemetry = Parse-EONBuildTelemetry $raw
                if ($eonTelemetry) {
                    $beacon = $eonTelemetry
                    $beacon.timestamp = [datetime]::UtcNow.ToString('o')
                    $beacon.source = 'EON_ASM'
                } else {
                    $beacon = $raw | ConvertFrom-Json -ErrorAction SilentlyContinue
                }
                
                if (-not $beacon) { continue }

                # Deduplication: 500ms sliding window on normalized fingerprint
                $fp = ($beacon.layer, $beacon.action, $beacon.panelName, $beacon.status -join '|')
                if ($dupWindow -contains $fp) { continue }
                $dupWindow.Enqueue($fp)
                if ($dupWindow.Count -gt $dupLimit) { $null = $dupWindow.Dequeue() }

                # Adaptive anomaly detection on numeric values
                $numericValue = 0
                if ($beacon.data -and $beacon.data.durationMs) { $numericValue = $beacon.data.durationMs }
                elseif ($beacon.entropy) { $numericValue = $beacon.entropy }
                elseif ($beacon.data -and $beacon.data.fileSizeBytes) { $numericValue = $beacon.data.fileSizeBytes / 1024 }
                
                if ($numericValue -gt 0) {
                    Update-Welford $numericValue
                    $anomaly = Test-Anomaly $numericValue
                    if ($anomaly.isAnomaly) {
                        $beacon.anomaly = @{ zScore=[math]::Round($anomaly.zScore,2); mean=[math]::Round($anomaly.mean,2); threshold='3-sigma' }
                        Write-Host "[ANOMALY] Z=$([math]::Round($anomaly.zScore,2)) on $($beacon.layer):$($beacon.action)" -ForegroundColor Magenta
                        # Auto-pulse alert to all registered targets
                        Broadcast-SovereignPulse 'ANOMALY_DETECTED' $beacon.anomaly
                    }
                }

                Write-BeaconLog $beacon

                # Real-time console pulse
                $elapsed = ([datetime]::UtcNow - $start).ToString('hh\:mm\:ss')
                $layer = $beacon.layer
                $action = $beacon.action
                $color = 'White'
                if ($beacon.anomaly) { $color = 'Magenta' }
                elseif ($beacon.status -eq 'FAIL' -or $beacon.status -eq 'ALIGNMENT_SKEWED') { $color = 'Red' }
                elseif ($beacon.status -eq 'SUCCESS' -or $beacon.status -eq 'ALIGNMENT_SECURE') { $color = 'Green' }
                
                Write-Host "[$elapsed] [$layer] $action" -NoNewline -ForegroundColor $color
                if ($beacon.panelName) { Write-Host " | panel=$($beacon.panelName)" -NoNewline -ForegroundColor $color }
                if ($beacon.status) { Write-Host " | status=$($beacon.status)" -NoNewline -ForegroundColor $color }
                if ($beacon.data) { Write-Host " | data=$($beacon.data | ConvertTo-Json -Compress)" -ForegroundColor $color }
                else { Write-Host -ForegroundColor $color }
                
                # Rolling compression every 1000 beacons
                if ((Get-Item $BeaconLog -ErrorAction SilentlyContinue).Length -gt 50MB) {
                    $rolled = Join-Path (Split-Path $BeaconLog) ("beacons_{0}.jsonl" -f [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss'))
                    Move-Item $BeaconLog $rolled -Force
                    Compress-OldBeaconLogs
                }
            }
            catch [System.Net.Sockets.SocketException] {
                Start-Sleep -Milliseconds 50
            }
        }
    }
    finally {
        $udp.Close()
        Write-Host "`n[LIVE] Collector stopped. Ingested $(@(Get-Content $BeaconLog).Count) total beacons."
        Build-Report
    }
}

# ─── HTML Report Builder with Charts ──────────────────────────────────
function Build-Report {
    Ensure-Dir
    $data = Get-SummaryData
    $ts = [datetime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss')

    # Beacon analytics
    $beaconCounts = @{}
    $panelCounts = @{}
    $hourlyCounts = @{}
    $anomalyCounts = 0
    $eonBuilds = @{ success=0; failed=0; entropySum=0.0; entropyCount=0 }
    
    foreach ($b in $data.beacons) {
        $key = "$($b.layer):$($b.action)"
        $beaconCounts[$key] = ($beaconCounts[$key] ?? 0) + 1
        if ($b.panelName) { $panelCounts[$b.panelName] = ($panelCounts[$b.panelName] ?? 0) + 1 }
        $h = if ($b.timestamp) { ([datetime]$b.timestamp).ToString('yyyy-MM-dd HH:00') } else { 'unknown' }
        $hourlyCounts[$h] = ($hourlyCounts[$h] ?? 0) + 1
        if ($b.anomaly) { $anomalyCounts++ }
        
        # EON ASM rollup
        if ($b.layer -eq 'EON_BUILD') {
            if ($b.status -eq 'COMPLETE') { $eonBuilds.success++ }
            else { $eonBuilds.failed++ }
        }
        if ($b.entropy) {
            $eonBuilds.entropySum += $b.entropy
            $eonBuilds.entropyCount++
        }
    }
    $topBeacons = $beaconCounts.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 10
    $topPanels  = $panelCounts.GetEnumerator()  | Sort-Object Value -Descending | Select-Object -First 5
    $hourlySeries = $hourlyCounts.GetEnumerator() | Sort-Object Name | Select-Object -Last 24
    $avgEntropy = if ($eonBuilds.entropyCount -gt 0) { [math]::Round($eonBuilds.entropySum / $eonBuilds.entropyCount, 4) } else { 0 }

    # Chart.js data JSON
    $chartLabels = $hourlySeries | ForEach-Object { $_.Name } | ConvertTo-Json
    $chartValues = $hourlySeries | ForEach-Object { $_.Value } | ConvertTo-Json

    $html = @"
<!DOCTYPE html>
<html><head><title>Sovereign Report</title>
<meta charset="utf-8">
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js"></script>
<style>
body{font-family:Segoe UI,sans-serif;background:#0d1117;color:#c9d1d9;padding:20px;margin:0}
h1{color:#00ff88;border-bottom:2px solid #00ff88}
h2{color:#58a6ff;margin-top:30px}
table{width:100%;border-collapse:collapse;margin:10px 0;font-size:14px}
th,td{padding:8px;text-align:left;border-bottom:1px solid #30363d}
th{background:#161b22;color:#00ff88}
.pass{color:#00ff88}.fail{color:#ff3366}
.card{background:#161b22;border:1px solid #30363d;border-radius:8px;padding:16px;margin:10px 0}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:16px}
.metric-big{font-size:32px;font-weight:700;color:#00ff88}
.metric-label{font-size:12px;color:#8b949e;text-transform:uppercase}
</style></head><body>
<h1>Sovereign Recovery Report</h1>
<p>Generated: $ts</p>

<div class="grid">
  <div class="card">
    <div class="metric-label">Health Status</div>
    <div class="metric-big">$($data.health.overall)</div>
  </div>
  <div class="card">
    <div class="metric-label">Total Beacons Ingested</div>
    <div class="metric-big">$($data.beacons.Count)</div>
  </div>
  <div class="card">
    <div class="metric-label">Active Panels</div>
    <div class="metric-big">$($panelCounts.Count)</div>
  </div>
  <div class="card">
    <div class="metric-label">Anomalies (Last 10)</div>
    <div class="metric-big">$($data.alerts.Count)</div>
  </div>
  <div class="card">
    <div class="metric-label">Last Update</div>
    <div class="metric-big" style="font-size:16px">$(if($data.update){'v'+$data.update.fromVersion+'->v'+$data.update.toVersion}else{'Never'})</div>
  </div>
  <div class="card">
    <div class="metric-label">Anomalies Detected</div>
    <div class="metric-big" style="color:#ff3366">$anomalyCounts</div>
  </div>
  <div class="card">
    <div class="metric-label">EON Builds (S/F)</div>
    <div class="metric-big" style="font-size:20px">$($eonBuilds.success)/$($eonBuilds.failed)</div>
  </div>
  <div class="card">
    <div class="metric-label">Avg Entropy</div>
    <div class="metric-big" style="font-size:20px">$avgEntropy</div>
  </div>
</div>

<h2>Sovereign Pulse Control</h2>
<div class="card">
  <button onclick="pulse('REBUILD_EON')">Rebuild EON Kernel</button>
  <button onclick="pulse('CLEAN_BUILD')">Clean Build</button>
  <button onclick="pulse('RUN_TESTS')">Run Integration Tests</button>
  <button onclick="pulse('SNAPSHOT_STATE')">Snapshot State</button>
  <div id="pulseStatus" style="margin-top:10px;font-family:monospace;color:#00ff88"></div>
</div>
<script>
function pulse(cmd) {
  fetch('http://localhost:9998/pulse?cmd='+cmd).then(r=>r.text()).then(t=>{
    document.getElementById('pulseStatus').innerText='['+new Date().toLocaleTimeString()+'] Sent: '+cmd;
  }).catch(e=>{
    document.getElementById('pulseStatus').innerText='['+new Date().toLocaleTimeString()+'] Pulse failed: '+e;
  });
}
</script>
<div class="card"><canvas id="hourlyChart" height="120"></canvas></div>

<h2>Top Beacon Actions</h2>
<table><tr><th>Layer:Action</th><th>Count</th></tr>
"@
    foreach ($b in $topBeacons) {
        $html += "<tr><td>$($b.Key)</td><td>$($b.Value)</td></tr>"
    }
    $html += "</table><h2>Top Panels</h2><table><tr><th>Panel</th><th>Pulses</th></tr>"
    foreach ($p in $topPanels) {
        $html += "<tr><td>$($p.Key)</td><td>$($p.Value)</td></tr>"
    }
    $html += "</table><h2>Health Checks</h2><table><tr><th>Check</th><th>Status</th><th>Detail</th></tr>"
    foreach ($c in $data.health.checks) {
        $cls = if ($c.pass) { 'pass' } else { 'fail' }
        $icon = if ($c.pass) { 'PASS' } else { 'FAIL' }
        $html += "<tr><td>$($c.name)</td><td class='$cls'>$icon</td><td>$($c.detail)</td></tr>"
    }
    $html += "</table><h2>Recent Metrics</h2><table><tr><th>Metric</th><th>Avg</th><th>Max</th><th>Count</th></tr>"
    foreach ($s in $data.stats) {
        $html += "<tr><td>$($s.metric)</td><td>$([math]::Round($s.avg,2))</td><td>$([math]::Round($s.max,2))</td><td>$($s.count)</td></tr>"
    }
    $html += "</table><h2>Recent Anomalies</h2><table><tr><th>Time</th><th>Metric</th><th>Value</th><th>Z-Score</th></tr>"
    foreach ($a in $data.alerts) {
        $html += "<tr><td>$($a.timestamp)</td><td>$($a.metric)</td><td>$($a.value)</td><td>$([math]::Round($a.zscore,2))</td></tr>"
    }
    $html += @"
</table>
<script>
const ctx = document.getElementById('hourlyChart').getContext('2d');
new Chart(ctx, {
  type: 'line',
  data: {
    labels: $chartLabels,
    datasets: [{
      label: 'Beacons / Hour',
      data: $chartValues,
      borderColor: '#00ff88',
      backgroundColor: 'rgba(0,255,136,0.1)',
      tension: 0.3,
      fill: true,
      pointRadius: 3
    }]
  },
  options: {
    responsive: true,
    plugins: { legend: { display: false } },
    scales: {
      x: { ticks: { color: '#8b949e' }, grid: { color: '#30363d' } },
      y: { ticks: { color: '#8b949e' }, grid: { color: '#30363d' }, beginAtZero: true }
    }
  }
});
</script>
</body></html>
"@
    $outFile = Join-Path $OutputDir ("report_{0}.html" -f [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss'))
    $html | Set-Content $outFile -Encoding UTF8
    Write-Host "[REPORT] Generated $outFile"
}

# ─── Dispatch ─────────────────────────────────────────────────────────
if ($Live) {
    Start-BeaconCollector
}
elseif ($Report) {
    Build-Report
}
else {
    Write-Host @"
Sovereign Report Generator + Live Telemetry Hub
Usage:
  .\SovereignReportGenerator.ps1 -Live    # Start UDP4 collector on port 9999
  .\SovereignReportGenerator.ps1 -Report  # Build one-off HTML report
"@
}
