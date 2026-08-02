#Requires -Version 5.1
# SovereignCli.ps1 — Command-line interface for the Sovereign Swarm
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet("status","ingest","telemetry","nodes","health","shutdown")]
    [string]$Command,

    [string]$BaseUrl = "http://localhost:8080",
    [string]$NodeId = "NODE-01",
    [string]$ScriptPath = $null,
    [string]$AuthToken = $null
)

$ErrorActionPreference = "Stop"

function Invoke-SovereignApi {
    param([string]$Method, [string]$Endpoint, [string]$Body = $null)
    $uri = "$BaseUrl/$Endpoint"
    $headers = @{ "Content-Type" = "application/json" }
    if ($AuthToken) { $headers["X-Sovereign-Token"] = $AuthToken }
    try {
        if ($Body) {
            return Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -Body $Body -TimeoutSec 10
        } else {
            return Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -TimeoutSec 10
        }
    } catch {
        Write-Error "API call failed: $($_.Exception.Message)"
        return $null
    }
}

switch ($Command) {
    "status" {
        $res = Invoke-SovereignApi -Method GET -Endpoint "status?node=$NodeId"
        if ($res) { $res | ConvertTo-Json -Depth 5 }
    }
    "nodes" {
        $res = Invoke-SovereignApi -Method GET -Endpoint "status"
        if ($res) {
            Write-Host "`n=== Swarm Summary ===" -ForegroundColor Cyan
            Write-Host "Timestamp: $($res.Timestamp)"
            Write-Host "Total Archives: $($res.TotalArchives)"
            Write-Host "Total Pending: $($res.TotalPending)"
            Write-Host "`nNodes:" -ForegroundColor Yellow
            foreach ($n in $res.Nodes) {
                Write-Host "  $($n.NodeId) | Archives: $($n.Archives) | Pending: $($n.Pending)"
            }
        }
    }
    "telemetry" {
        $uri = "$BaseUrl/telemetry?node=$NodeId"
        $headers = @{}
        if ($AuthToken) { $headers["X-Sovereign-Token"] = $AuthToken }
        try {
            $csv = Invoke-RestMethod -Uri $uri -Method GET -Headers $headers -TimeoutSec 10
            Write-Host "`n=== Telemetry for $NodeId ===" -ForegroundColor Cyan
            $csv
        } catch {
            Write-Error "Failed to fetch telemetry: $($_.Exception.Message)"
        }
    }
    "ingest" {
        if (-not $ScriptPath -or -not (Test-Path $ScriptPath)) {
            Write-Error "ScriptPath is required for ingest and must exist."
            exit 1
        }
        $script = Get-Content -Path $ScriptPath -Raw -Encoding utf8
        $payload = @{ NodeId = $NodeId; Script = $script } | ConvertTo-Json -Compress -Depth 3
        $res = Invoke-SovereignApi -Method POST -Endpoint "ingest" -Body $payload
        if ($res) {
            Write-Host "[INGEST] Status: $($res.status) | File: $($res.file)" -ForegroundColor Green
        }
    }
    "health" {
        $res = Invoke-SovereignApi -Method GET -Endpoint "status"
        if ($res) {
            $online = ($res.Nodes | Where-Object { $_.Pending -ge 0 }).Count
            $total = $res.Nodes.Count
            $rate = if ($total -gt 0) { [math]::Round(($online / $total) * 100, 1) } else { 0 }
            Write-Host "`n=== Health Check ===" -ForegroundColor Cyan
            Write-Host "Nodes Online: $online / $total ($rate%)"
            Write-Host "Total Archives: $($res.TotalArchives)"
            Write-Host "Total Pending: $($res.TotalPending)"
            if ($rate -ge 95) { Write-Host "Status: HEALTHY" -ForegroundColor Green }
            elseif ($rate -ge 70) { Write-Host "Status: DEGRADED" -ForegroundColor Yellow }
            else { Write-Host "Status: CRITICAL" -ForegroundColor Red }
        }
    }
    "shutdown" {
        $res = Invoke-SovereignApi -Method POST -Endpoint "shutdown"
        if ($res) { Write-Host "[SHUTDOWN] $($res.status)" -ForegroundColor Yellow }
    }
}
