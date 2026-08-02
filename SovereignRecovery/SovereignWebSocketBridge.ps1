#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign TCP Telemetry Bridge - Real-time bidirectional messaging.
.DESCRIPTION
    Uses TcpListener to accept persistent TCP connections,
    broadcasts length-prefixed JSON frames to all connected clients,
    and handles live telemetry streaming from FileSystemWatcher events.
#>
param(
    [int]$Port = 8083,
    [string]$TelemetryPath = 'C:\RawrXD\SovereignRecovery\telemetry.jsonl'
)

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any,$Port)
$clients = [System.Collections.Generic.List[System.Net.Sockets.TcpClient]]::new()
$clientLocks = [System.Collections.Generic.Dictionary[System.Net.Sockets.TcpClient,System.Object]]::new()
$listener.Start()
Write-Host "[TCP] Telemetry bridge listening on port $Port"

function Send-FramedMessage([System.Net.Sockets.TcpClient]$Client,[byte[]]$Data) {
    try {
        $stream = $Client.GetStream()
        $lengthBytes = [BitConverter]::GetBytes([uint32]$Data.Length)
        if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($lengthBytes) }
        $stream.Write($lengthBytes,0,4)
        $stream.Write($Data,0,$Data.Length)
        $stream.Flush()
        return $true
    } catch { return $false }
}

function Broadcast-Message([string]$msg) {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($msg)
    $dead = [System.Collections.Generic.List[System.Net.Sockets.TcpClient]]::new()
    foreach ($c in $clients) {
        if (-not (Send-FramedMessage -Client $c -Data $bytes)) {
            $dead.Add($c)
        }
    }
    foreach ($d in $dead) {
        $clients.Remove($d)
        try { $d.Close() } catch {}
    }
}

function Accept-Clients {
    while ($listener.Server.IsBound) {
        try {
            $client = $listener.AcceptTcpClient()
            $client.NoDelay = $true
            $clients.Add($client)
            Write-Host "[TCP] Client connected from $($client.Client.RemoteEndPoint) ($($clients.Count) total)"
        } catch { break }
    }
}
$acceptJob = Start-Job -ScriptBlock ${function:Accept-Clients} -ArgumentList $listener,$clients

$telemetryDir = Split-Path $TelemetryPath
if (-not (Test-Path $telemetryDir)) {
    New-Item -ItemType Directory -Path $telemetryDir -Force | Out-Null
}
if (-not (Test-Path $TelemetryPath)) {
    New-Item -ItemType File -Path $TelemetryPath -Force | Out-Null
}

$watcher = [System.IO.FileSystemWatcher]::new($telemetryDir,'*.jsonl')
$watcher.NotifyFilter = [System.IO.NotifyFilters]::LastWrite
Register-ObjectEvent $watcher Changed -Action {
    try {
        $lines = Get-Content $TelemetryPath -ErrorAction SilentlyContinue
        $last = $lines | Select-Object -Last 1
        if ($last) { Broadcast-Message $last }
    } catch {}
} | Out-Null

Write-Host "[TCP] Bridge active. Press Ctrl+C to terminate."
while ($true) {
    Start-Sleep -Seconds 1
}
