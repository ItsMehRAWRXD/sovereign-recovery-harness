#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Watchdog - System-wide hang and deadlock detector.
.DESCRIPTION
    Monitors critical threads and processes for heartbeat timeouts.
    If a target misses N heartbeats, triggers recovery actions.
#>
param(
    [string]$WatchConfig = 'C:\RawrXD\SovereignRecovery\watchdog.json',
    [int]$PollSeconds    = 5
)

function Load-Config {
    if (Test-Path $WatchConfig) {
        try { return Get-Content $WatchConfig -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ targets=@() } }
    }
    return @{ targets = @(
        @{ name='SovereignServerBackend'; heartbeatFile='C:\RawrXD\SovereignRecovery\heartbeat_backend.json'; maxMisses=3; action='restart' },
        @{ name='SovereignStreamProcessor'; heartbeatFile='C:\RawrXD\SovereignRecovery\heartbeat_stream.json'; maxMisses=3; action='restart' }
    )}
}
function Save-Config([hashtable]$cfg) {
    $cfg | ConvertTo-Json -Depth 5 | Set-Content $WatchConfig -Encoding UTF8
}
function Check-Target([hashtable]$target) {
    if (-not (Test-Path $target.heartbeatFile)) {
        Write-Warning "[WATCHDOG] $($target.name) heartbeat file missing"
        return $false
    }
    try {
        $hb = Get-Content $target.heartbeatFile -Raw | ConvertFrom-Json
        $last = [datetime]::Parse($hb.timestamp)
        $misses = [math]::Floor(([datetime]::UtcNow - $last).TotalSeconds / $PollSeconds)
        if ($misses -ge $target.maxMisses) {
            Write-Warning "[WATCHDOG] $($target.name) missed $misses heartbeats"
            return $false
        }
        return $true
    } catch {
        Write-Warning "[WATCHDOG] $($target.name) heartbeat parse error"
        return $false
    }
}
function Invoke-Recovery([hashtable]$target) {
    switch ($target.action) {
        'restart' {
            Get-Process | Where-Object { $_.ProcessName -like "*$($target.name)*" } | ForEach-Object {
                Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
            }
            Start-Sleep -Seconds 2
            if ($target.scriptPath -and (Test-Path $target.scriptPath)) {
                Start-Process pwsh -ArgumentList '-NoProfile','-File',$target.scriptPath -WindowStyle Hidden
                Write-Host "[WATCHDOG] Restarted $($target.name)"
            }
        }
        'alert' {
            Write-Error "[WATCHDOG] ALERT: $($target.name) is unresponsive"
        }
        'kill' {
            Get-Process | Where-Object { $_.ProcessName -like "*$($target.name)*" } | ForEach-Object {
                Stop-Process -Id $_.Id -Force
                Write-Host "[WATCHDOG] Killed $($target.name)"
            }
        }
    }
}

$cfg = Load-Config
if (-not (Test-Path $WatchConfig)) { Save-Config $cfg }
Write-Host "[WATCHDOG] Monitoring $($cfg.targets.Count) targets every ${PollSeconds}s"
while ($true) {
    $cfg = Load-Config
    foreach ($t in $cfg.targets) {
        if (-not (Check-Target $t)) {
            Invoke-Recovery $t
        }
    }
    Start-Sleep -Seconds $PollSeconds
}
