#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Telemetry Sink - Ingests and stores metrics from remote nodes.
.DESCRIPTION
    HttpListener endpoint that accepts POST JSON metrics batches
    and appends them to a time-series JSONL store.
#>
param(
    [string]$ListenUri   = 'http://localhost:8081/',
    [string]$StorePath  = 'C:\RawrXD\SovereignRecovery\telemetry.jsonl'
)

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($ListenUri)
try {
    $listener.Start()
    Write-Host "[SINK] Listening on $ListenUri"
} catch {
    Write-Error "Failed to start listener: $($_.Exception.Message)"
    exit 1
}

$dir = Split-Path $StorePath
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

while ($listener.IsListening) {
    try {
        $ctx = $listener.GetContext()
        $req = $ctx.Request; $res = $ctx.Response
        if ($req.HttpMethod -eq 'POST' -and $req.Url.AbsolutePath -eq '/ingest') {
            $reader = [System.IO.StreamReader]::new($req.InputStream)
            $body = $reader.ReadToEnd()
            $reader.Close()
            try {
                $batch = $body | ConvertFrom-Json
                foreach ($pt in $batch) {
                    $pt.receivedAt = [datetime]::UtcNow.ToString('o')
                    $pt | ConvertTo-Json -Compress | Add-Content $StorePath -Encoding UTF8
                }
                $res.StatusCode = 202
                $msg = '{"status":"accepted","count":' + $batch.Count + '}'
            } catch {
                $res.StatusCode = 400
                $msg = '{"status":"error","detail":"' + $_.Exception.Message + '"}'
            }
        } else {
            $res.StatusCode = 404
            $msg = '{"status":"not_found"}'
        }
        $buf = [System.Text.Encoding]::UTF8.GetBytes($msg)
        $res.ContentType = 'application/json'
        $res.ContentLength64 = $buf.Length
        $res.OutputStream.Write($buf,0,$buf.Length)
        $res.OutputStream.Close()
    } catch [System.ObjectDisposedException] {
        break
    } catch {
        Write-Warning "[SINK] Handler error: $($_.Exception.Message)"
    }
}
$listener.Close()
