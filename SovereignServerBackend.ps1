#Requires -Version 5.1
param(
    [int]$Port = 8080,
    [string]$SwarmRoot = "C:\RawrXD\SwarmTest",
    [string]$AuthToken = $null
)

$ErrorActionPreference = "Stop"
$listener = New-Object System.Net.HttpListener
$prefix = "http://+:${Port}/"
$listener.Prefixes.Add($prefix)
try { $listener.Start() } catch { $listener.Prefixes.Clear(); $listener.Prefixes.Add("http://localhost:${Port}/"); $listener.Start() }

Write-Host "[BACKEND] SovereignServerBackend listening on $prefix" -ForegroundColor Cyan

function Send-Response {
    param([System.Net.HttpListenerResponse]$Response, [int]$StatusCode = 200, [string]$Body = "", [string]$ContentType = "application/json")
    $Response.StatusCode = $StatusCode
    $Response.ContentType = $ContentType
    $Response.Headers.Add("Access-Control-Allow-Origin", "*")
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Get-NodeStatus {
    param([string]$NodeId)
    $nodeDir = Join-Path $SwarmRoot $NodeId
    $backupDir = Join-Path $nodeDir "Backups"
    $inboxDir = Join-Path $nodeDir "InboundStream"
    $logDir = Join-Path $nodeDir "Logs"
    $archives = if (Test-Path $backupDir) { (Get-ChildItem $backupDir -Filter "patch_rec_*" -ErrorAction SilentlyContinue).Count } else { 0 }
    $pending = if (Test-Path $inboxDir) { (Get-ChildItem $inboxDir -Filter "*.ps1" -ErrorAction SilentlyContinue).Count } else { 0 }
    $lastLog = if (Test-Path $logDir) { Get-ChildItem $logDir -Filter "telemetry.csv" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object { $_.LastWriteTime.ToString("o") } } else { $null }
    return @{
        NodeId = $NodeId
        Archives = $archives
        Pending = $pending
        LastTelemetry = $lastLog
        Online = $true
    } | ConvertTo-Json -Depth 3
}

function Get-SwarmSummary {
    $nodes = @("NODE-01","NODE-02","NODE-03")
    $summary = foreach ($n in $nodes) {
        $nodeDir = Join-Path $SwarmRoot $n
        $backupDir = Join-Path $nodeDir "Backups"
        $inboxDir = Join-Path $nodeDir "InboundStream"
        $archives = if (Test-Path $backupDir) { (Get-ChildItem $backupDir -Filter "patch_rec_*" -ErrorAction SilentlyContinue).Count } else { 0 }
        $pending = if (Test-Path $inboxDir) { (Get-ChildItem $inboxDir -Filter "*.ps1" -ErrorAction SilentlyContinue).Count } else { 0 }
        [PSCustomObject]@{ NodeId = $n; Archives = $archives; Pending = $pending }
    }
    return @{ Nodes = $summary; TotalArchives = ($summary | Measure-Object Archives -Sum).Sum; TotalPending = ($summary | Measure-Object Pending -Sum).Sum; Timestamp = (Get-Date -Format "o") } | ConvertTo-Json -Depth 5
}

function Get-TelemetryCSV {
    param([string]$NodeId)
    $logFile = Join-Path $SwarmRoot $NodeId "Logs\telemetry.csv"
    if (Test-Path $logFile) { return Get-Content -Path $logFile -Raw }
    return "Timestamp,NodeId,FileName,Action,Success,LatencyMs,Error`n"
}

while ($listener.IsListening) {
    try {
        $ctx = $listener.GetContext()
        $req = $ctx.Request
        $res = $ctx.Response
        $path = $req.Url.AbsolutePath.TrimStart('/')
        $method = $req.HttpMethod

        if ($AuthToken -and $req.Headers["X-Sovereign-Token"] -ne $AuthToken) {
            Send-Response -Response $res -StatusCode 401 -Body '{"error":"Unauthorized"}'
            continue
        }

        if ($method -eq "OPTIONS") { Send-Response -Response $res -StatusCode 204 -Body ""; continue }

        switch -wildcard ("$method $path") {
            "GET status" {
                $node = $req.QueryString["node"]
                if ($node) { Send-Response -Response $res -Body (Get-NodeStatus -NodeId $node) }
                else { Send-Response -Response $res -Body (Get-SwarmSummary) }
            }
            "GET telemetry" {
                $node = $req.QueryString["node"]
                if ($node) { Send-Response -Response $res -Body (Get-TelemetryCSV -NodeId $node) -ContentType "text/csv" }
                else { Send-Response -Response $res -StatusCode 400 -Body '{"error":"Missing node parameter"}' }
            }
            "POST ingest" {
                $reader = New-Object System.IO.StreamReader($req.InputStream, $req.ContentEncoding)
                $body = $reader.ReadToEnd()
                $reader.Close()
                $payload = $body | ConvertFrom-Json -ErrorAction SilentlyContinue
                if (-not $payload -or -not $payload.NodeId -or -not $payload.Script) {
                    Send-Response -Response $res -StatusCode 400 -Body '{"error":"Invalid payload. Requires NodeId and Script"}'
                    continue
                }
                $inbox = Join-Path $SwarmRoot $payload.NodeId "InboundStream"
                if (-not (Test-Path $inbox)) { New-Item -ItemType Directory -Path $inbox -Force | Out-Null }
                $fileName = "ingest_$(Get-Date -Format 'yyyyMMdd_HHmmss_fff').ps1"
                $payload.Script | Out-File -FilePath (Join-Path $inbox $fileName) -Encoding utf8
                Send-Response -Response $res -Body "{\"status\":\"queued\",\"file\":\"$fileName\"}"
            }
            "POST shutdown" {
                Send-Response -Response $res -Body '{"status":"shutting_down"}'
                $listener.Stop()
                break
            }
            default {
                Send-Response -Response $res -StatusCode 404 -Body '{"error":"Not Found"}'
            }
        }
    }
    catch [System.Net.HttpListenerException] {
        if ($_.Exception.ErrorCode -eq 995) { break }
        Write-Warning "HttpListenerException: $($_.Exception.Message)"
    }
    catch {
        Write-Warning "Backend error: $($_.Exception.Message)"
    }
}

Write-Host "[BACKEND] SovereignServerBackend stopped." -ForegroundColor Yellow
