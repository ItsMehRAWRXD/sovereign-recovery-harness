# ==============================================================================
# SECTION 39: SOVEREIGN WEB DASHBOARD - HTML SERVER WITH LIVE TELEMETRY
# ==============================================================================
param([int]$Port = 8080)

$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add("http://localhost:$Port/")
try { $Listener.Start() } catch { Write-Host "[DASHBOARD] Failed to bind port $Port" -ForegroundColor Red; return }

Write-Host "[DASHBOARD] Live HTML dashboard serving on http://localhost:$Port" -ForegroundColor Green

function Get-ClusterSnapshot {
    $SwarmRoot = "C:\RawrXD\SwarmTest"
    $Nodes = @()
    if (Test-Path $SwarmRoot) {
        foreach ($NodeDir in (Get-ChildItem $SwarmRoot -Directory -ErrorAction SilentlyContinue)) {
            $BackupPath = Join-Path $NodeDir.FullName "Backups"
            $InboundPath = Join-Path $NodeDir.FullName "InboundStream"
            $Archives = if (Test-Path $BackupPath) { (Get-ChildItem $BackupPath -Filter "patch_rec_#*.ps1" -ErrorAction SilentlyContinue).Count } else { 0 }
            $Pending = if (Test-Path $InboundPath) { (Get-ChildItem $InboundPath -Filter "*.txt" -ErrorAction SilentlyContinue).Count } else { 0 }
            $NodeStatus = "ONLINE"
            $NodeName = $NodeDir.Name
            $ProcPattern = if ($NodeName -match '^node_(\d+)$') { "sovereign_node_$($matches[1])" } else { $NodeName }
            $RunningProcs = Get-Process | Where-Object { $_.ProcessName -like "*$ProcPattern*" -or $_.ProcessName -match 'sovereign|harness|recovery' } -ErrorAction SilentlyContinue
            if (-not $RunningProcs) {
                $HeartbeatFile = Join-Path $NodeDir.FullName "heartbeat.txt"
                if (Test-Path $HeartbeatFile) {
                    $LastBeat = (Get-Item $HeartbeatFile).LastWriteTimeUtc
                    if (([DateTime]::UtcNow - $LastBeat).TotalMinutes -gt 5) {
                        $NodeStatus = "OFFLINE"
                    }
                } else {
                    $NodeStatus = "UNKNOWN"
                }
            }
            $Nodes += [PSCustomObject]@{ Name = $NodeName; Archives = $Archives; Pending = $Pending; Status = $NodeStatus }
        }
    }
    return $Nodes
}

function Build-HtmlDashboard {
    $Snapshot = Get-ClusterSnapshot
    $TotalArchives = ($Snapshot | Measure-Object -Property Archives -Sum).Sum
    $TotalPending = ($Snapshot | Measure-Object -Property Pending -Sum).Sum
    $OnlineCount = ($Snapshot | Where-Object { $_.Status -eq "ONLINE" }).Count

    $NodeRows = ""
    foreach ($Node in $Snapshot) {
        $Color = if ($Node.Pending -eq 0) { "#4ade80" } else { "#fbbf24" }
        $NodeRows += "<tr><td>$($Node.Name)</td><td style='color:$Color'>$($Node.Status)</td><td>$($Node.Archives)</td><td>$($Node.Pending)</td></tr>"
    }

    return @"
<!DOCTYPE html>
<html>
<head>
    <meta http-equiv="refresh" content="5">
    <title>Sovereign Swarm Dashboard</title>
    <style>
        body { font-family: 'Segoe UI', sans-serif; background: #0f172a; color: #e2e8f0; margin: 40px; }
        .card { background: #1e293b; padding: 24px; border-radius: 12px; border: 1px solid #334155; margin-bottom: 20px; }
        h1 { color: #38bdf8; } h2 { color: #94a3b8; }
        .grid { display: grid; grid-template-columns: repeat(3,1fr); gap: 20px; }
        .metric { font-size: 32px; font-weight: bold; } .label { font-size: 13px; color: #64748b; }
        table { width: 100%; border-collapse: collapse; }
        th, td { padding: 10px; text-align: left; border-bottom: 1px solid #334155; }
        th { color: #38bdf8; } .green { color: #4ade80; } .yellow { color: #fbbf24; }
    </style>
</head>
<body>
    <div class="card">
        <h1>SOVEREIGN SWARM DASHBOARD</h1>
        <h2>Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</h2>
        <div class="grid">
            <div><div class="metric green">$TotalArchives</div><div class="label">Total Archives</div></div>
            <div><div class="metric yellow">$TotalPending</div><div class="label">Pending Files</div></div>
            <div><div class="metric">$OnlineCount / $(@($Snapshot).Count)</div><div class="label">Online Nodes</div></div>
        </div>
    </div>
    <div class="card">
        <h2>Node Status</h2>
        <table><thead><tr><th>Node</th><th>Status</th><th>Archives</th><th>Pending</th></tr></thead>
        <tbody>$NodeRows</tbody></table>
    </div>
</body>
</html>
"@
}

try {
    while ($Listener.IsListening) {
        try { $Context = $Listener.GetContext() }
        catch [System.ObjectDisposedException] { break }
        catch [System.InvalidOperationException] { break }
        catch { if (-not $Listener.IsListening) { break }; continue }

        if ($null -eq $Context) { continue }
        $Response = $Context.Response

        try {
            $Html = Build-HtmlDashboard
            $Bytes = [System.Text.Encoding]::UTF8.GetBytes($Html)
            $Response.ContentType = "text/html"
            $Response.ContentLength64 = $Bytes.Length
            $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
            $Response.OutputStream.Flush()
        } catch {}
        finally {
            if ($Response) {
                try { $Response.OutputStream.Close() } catch {}
                try { $Response.Close() } catch {}
            }
        }
    }
} finally {
    if ($Listener) {
        try { if ($Listener.IsListening) { $Listener.Stop() } } catch {}
        try { $Listener.Close() } catch {}
    }
}