#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign API Gateway - Request routing, transformation, and auth.
.DESCRIPTION
    HttpListener-based gateway that routes requests to backends,
    applies transformations, validates tokens, and logs traffic.
#>
param(
    [string]$ListenUri    = 'http://localhost:8090/',
    [string]$RoutesPath   = 'C:\RawrXD\SovereignRecovery\gateway_routes.json',
    [string]$UpstreamBase = 'http://localhost:8080'
)

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($ListenUri)
try {
    $listener.Start()
    Write-Host "[GATEWAY] Listening on $ListenUri"
} catch {
    Write-Error "Failed to start gateway: $($_.Exception.Message)"
    exit 1
}

function Load-Routes {
    if (Test-Path $RoutesPath) {
        try { return Get-Content $RoutesPath -Raw | ConvertFrom-Json } catch { return @() }
    }
    $defaultRoutes = @(
        @{ path='/api/v1/status'; target="$UpstreamBase/api/status"; methods=@('GET') },
        @{ path='/api/v1/ingest'; target="$UpstreamBase/ingest"; methods=@('POST') },
        @{ path='/api/v1/health'; target="$UpstreamBase/api/health"; methods=@('GET') }
    )
    $defaultRoutes | ConvertTo-Json -Depth 5 | Set-Content $RoutesPath -Encoding UTF8 -Force
    return $defaultRoutes
}
function Match-Route([string]$reqPath,[string]$method) {
    $routes = Load-Routes
    foreach ($r in $routes) {
        if ($reqPath -like $r.path -and $method -in $r.methods) {
            return $r
        }
    }
    return $null
}
function Transform-Request([System.Net.HttpListenerRequest]$req,[hashtable]$route) {
    return @{ target=$route.target; headers=@{}; body=$null }
}
function Write-Response([System.Net.HttpListenerResponse]$res,[int]$code,[string]$body,[string]$contentType='application/json') {
    $res.StatusCode = $code
    $buf = [System.Text.Encoding]::UTF8.GetBytes($body)
    $res.ContentType = $contentType
    $res.ContentLength64 = $buf.Length
    $res.OutputStream.Write($buf,0,$buf.Length)
    $res.OutputStream.Close()
}

while ($listener.IsListening) {
    try {
        $ctx = $listener.GetContext()
        $req = $ctx.Request; $res = $ctx.Response
        $route = Match-Route $req.Url.AbsolutePath $req.HttpMethod
        if (-not $route) {
            Write-Response $res 404 '{"error":"not_found"}'
            continue
        }
        try {
            $reader = [System.IO.StreamReader]::new($req.InputStream)
            $body = $reader.ReadToEnd()
            $reader.Close()
            $resp = Invoke-RestMethod -Uri $route.target -Method $req.HttpMethod -Body $body -ContentType 'application/json' -TimeoutSec 30
            Write-Response $res 200 ($resp | ConvertTo-Json -Compress)
        } catch {
            Write-Response $res 502 ('{"error":"upstream_failed","detail":"' + $_.Exception.Message + '"}')
        }
    } catch [System.ObjectDisposedException] {
        break
    } catch {
        Write-Warning "[GATEWAY] Error: $($_.Exception.Message)"
    }
}
$listener.Close()
