#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Process Guardian - Watches and restarts critical processes.
.DESCRIPTION
    Monitors configured process names. If a process dies or exceeds
    resource thresholds, it is killed and restarted cleanly.
#>
param(
    [string]$GuardConfig = 'C:\RawrXD\SovereignRecovery\guardian.json',
    [int]$PollSeconds    = 10
)

function Load-Config {
    if (Test-Path $GuardConfig) {
        try { return Get-Content $GuardConfig -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ processes=@() } }
    }
    return @{ processes = @(
        @{ name='SovereignServerBackend'; path='C:\RawrXD\SovereignRecovery\SovereignServerBackend.ps1'; maxCpu=80; maxMemMB=512 },
        @{ name='SovereignStreamProcessor'; path='C:\RawrXD\SovereignRecovery\SovereignStreamProcessor.ps1'; maxCpu=80; maxMemMB=512 }
    )}
}
function Save-Config([hashtable]$cfg) {
    $cfg | ConvertTo-Json -Depth 5 | Set-Content $GuardConfig -Encoding UTF8
}
function Restart-GuardedProcess([hashtable]$proc) {
    Get-Process | Where-Object { $_.ProcessName -like "*$($proc.name)*" } | ForEach-Object {
        Write-Warning "[GUARDIAN] Killing stale $($_.ProcessName) PID $($_.Id)"
        Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
    if ($proc.path -and (Test-Path $proc.path)) {
        Start-Process pwsh -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',$proc.path -WindowStyle Hidden
        Write-Host "[GUARDIAN] Restarted $($proc.name)"
    }
}
function Check-Process([hashtable]$proc) {
    $p = Get-Process | Where-Object { $_.ProcessName -like "*$($proc.name)*" } | Select-Object -First 1
    if (-not $p) {
        Write-Warning "[GUARDIAN] $($proc.name) not found - restarting"
        Restart-GuardedProcess $proc
        return
    }
    $cpu = 0; $mem = [math]::Round($p.WorkingSet64 / 1MB,2)
    try { $cpu = $p.CPU } catch {}
    if ($cpu -gt $proc.maxCpu -or $mem -gt $proc.maxMemMB) {
        Write-Warning "[GUARDIAN] $($proc.name) exceeded limits (CPU:${cpu}% MEM:${mem}MB) - restarting"
        Restart-GuardedProcess $proc
    }
}

$cfg = Load-Config
if (-not (Test-Path $GuardConfig)) { Save-Config $cfg }
Write-Host "[GUARDIAN] Watching $($cfg.processes.Count) processes every ${PollSeconds}s"
while ($true) {
    $cfg = Load-Config
    foreach ($p in $cfg.processes) { Check-Process $p }
    Start-Sleep -Seconds $PollSeconds
}
