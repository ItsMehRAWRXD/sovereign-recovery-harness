# ==============================================================================
# SECTION 45: SOVEREIGN HEARTBEAT - LIVENESS PROBE & HEALTH CHECK
# ==============================================================================
param(
    [string]$HeartbeatPath = "C:\RawrXD\sovereign_heartbeat.json",
    [int]$IntervalSeconds = 15
)

function Write-Heartbeat {
    $Beat = [PSCustomObject]@{
        Timestamp = (Get-Date).ToUniversalTime().ToString("o")
        ProcessId = $PID
        ProcessName = $Process.ProcessName
        CPU = [Math]::Round($Process.CPU, 2)
        MemoryMB = [Math]::Round(($Process.WorkingSet / 1MB), 2)
        Handles = $Process.HandleCount
        UptimeSeconds = [Math]::Round(((Get-Date) - $Process.StartTime).TotalSeconds, 0)
        Status = "ALIVE"
    }
    $Beat | ConvertTo-Json -Depth 2 | Out-File -FilePath $HeartbeatPath -Encoding utf8 -Force
    return $Beat
}

function Test-Heartbeat {
    param([string]$Path = "C:\RawrXD\sovereign_heartbeat.json", [int]$StaleThresholdSeconds = 60)

    if (-not (Test-Path $Path)) {
        return [PSCustomObject]@{ Status = "DEAD"; Reason = "No heartbeat file found" }
    }

    try {
        $Beat = Get-Content -Path $Path -Raw | ConvertFrom-Json
        $BeatTime = [DateTime]::Parse($Beat.Timestamp)
        $Age = ((Get-Date).ToUniversalTime() - $BeatTime).TotalSeconds

        if ($Age -gt $StaleThresholdSeconds) {
            return [PSCustomObject]@{ Status = "STALE"; Reason = "Heartbeat is $([Math]::Round($Age,0))s old"; LastBeat = $Beat }
        }
        $Beat | Add-Member -NotePropertyName AgeSeconds -NotePropertyValue ([Math]::Round($Age, 0)) -PassThru
        return $Beat
    } catch {
        return [PSCustomObject]@{ Status = "CORRUPT"; Reason = "Heartbeat file unreadable: $_" }
    }
}

function Show-HeartbeatStatus {
    $Status = Test-Heartbeat
    Write-Host "`n[HEARTBEAT] Status: $($Status.Status)" -ForegroundColor $(if ($Status.Status -eq "ALIVE") { "Green" } else { "Red" })
    if ($Status.Status -eq "ALIVE") {
        Write-Host "  PID: $($Status.ProcessId) | CPU: $($Status.CPU)% | RAM: $($Status.MemoryMB) MB | Uptime: $($Status.UptimeSeconds)s | Age: $($Status.AgeSeconds)s" -ForegroundColor Gray
    } elseif ($Status.Reason) {
        Write-Host "  Reason: $($Status.Reason)" -ForegroundColor Yellow
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    $Process = Get-Process -Id $PID
    $updateCheckCounter = 0
    $updateCheckInterval = [Math]::Max(1, [int]($IntervalSeconds * 60 / $IntervalSeconds)) # ~every 60 min
    Write-Host "[HEARTBEAT] Liveness probe active (interval: $IntervalSeconds s)" -ForegroundColor Cyan
    while ($true) {
        Write-Heartbeat
        $updateCheckCounter++
        if ($updateCheckCounter -ge $updateCheckInterval) {
            $updateCheckCounter = 0
            try {
                $updateMarker = "C:\RawrXD\SovereignRecovery\.restart_signal.json"
                if (Test-Path $updateMarker) {
                    Write-Host "[HEARTBEAT] Restart signal detected, triggering framework restart" -ForegroundColor Yellow
                    Remove-Item $updateMarker -Force -ErrorAction SilentlyContinue
                    & "C:\RawrXD\SovereignRecovery\SovereignBootstrapper.ps1"
                }
            } catch { Write-Warning "[HEARTBEAT] Update check failed: $_" }
        }
        Start-Sleep -Seconds $IntervalSeconds
    }
}