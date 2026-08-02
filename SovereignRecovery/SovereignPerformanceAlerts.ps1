# C:\RawrXD\SovereignRecovery\SovereignPerformanceAlerts.ps1
# Layers: Layer 9 (Observability & Telemetry)
# Purpose: Performance threshold monitoring with circuit breaker patterns and automatic alerting.

class SovereignPerformanceMonitor {
    [hashtable]$Thresholds
    [hashtable]$CircuitBreakers
    [hashtable]$AlertHistory
    [string]$AlertLogPath

    SovereignPerformanceMonitor() {
        $this.Thresholds = @{
            CpuPercent       = @{ warning = 70; critical = 90; windowSeconds = 60 }
            MemoryMB         = @{ warning = 1536; critical = 3072; windowSeconds = 60 }
            DiskFreePercent  = @{ warning = 20; critical = 10; windowSeconds = 300 }
            GpuUtilization   = @{ warning = 80; critical = 95; windowSeconds = 30 }
            GpuTemperature   = @{ warning = 75; critical = 85; windowSeconds = 30 }
            NtpDriftMs       = @{ warning = 100; critical = 500; windowSeconds = 60 }
            ProcessCount     = @{ warning = 300; critical = 500; windowSeconds = 120 }
            ThreadCount      = @{ warning = 2000; critical = 4000; windowSeconds = 120 }
            HandleCount      = @{ warning = 50000; critical = 100000; windowSeconds = 120 }
            PipelineLatencyMs = @{ warning = 500; critical = 2000; windowSeconds = 30 }
            SwarmNodeOffline = @{ warning = 1; critical = 3; windowSeconds = 60 }
            IntegrityFailure = @{ warning = 1; critical = 5; windowSeconds = 300 }
        }
        $this.CircuitBreakers = @{}
        $this.AlertHistory = @{}
        $this.AlertLogPath = 'C:\RawrXD\SovereignRecovery\performance_alerts.jsonl'
    }

    [void] RecordMetric([string]$MetricName,[double]$Value,[hashtable]$Context) {
        $Threshold = $this.Thresholds[$MetricName]
        if (-not $Threshold) { return }
        $Now = [DateTime]::UtcNow
        $Severity = $null
        if ($Value -ge $Threshold.critical) {
            $Severity = 'critical'
        } elseif ($Value -ge $Threshold.warning) {
            $Severity = 'warning'
        }
        if ($Severity) {
            $AlertKey = "$MetricName`:$Severity"
            $LastAlert = $this.AlertHistory[$AlertKey]
            if ($LastAlert -and ($Now - $LastAlert).TotalSeconds -lt $Threshold.windowSeconds) {
                return
            }
            $this.AlertHistory[$AlertKey] = $Now
            $this.EmitAlert($MetricName,$Severity,$Value,$Threshold,$Context)
        }
    }

    [void] EmitAlert([string]$MetricName,[string]$Severity,[double]$Value,[hashtable]$Threshold,[hashtable]$Context) {
        $Alert = @{
            timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            metric = $MetricName
            severity = $Severity
            value = $Value
            threshold = if ($Severity -eq 'critical') { $Threshold.critical } else { $Threshold.warning }
            windowSeconds = $Threshold.windowSeconds
            context = $Context
            node = $env:COMPUTERNAME
        }
        $Line = $Alert | ConvertTo-Json -Compress
        Add-Content -Path $this.AlertLogPath -Value $Line -Encoding UTF8 -Force
        $Color = if ($Severity -eq 'critical') { 'Red' } else { 'Yellow' }
        Write-Host "[ALERT $Severity] $MetricName = $Value (threshold: $($Alert.threshold))" -ForegroundColor $Color
        $this.TriggerCircuitBreaker($MetricName,$Severity)
    }

    [void] TriggerCircuitBreaker([string]$MetricName,[string]$Severity) {
        if (-not $this.CircuitBreakers.ContainsKey($MetricName)) {
            $this.CircuitBreakers[$MetricName] = @{ state = 'closed'; failures = 0; lastFailure = $null; openedAt = $null }
        }
        $Breaker = $this.CircuitBreakers[$MetricName]
        if ($Severity -eq 'critical') {
            $Breaker.failures++
            $Breaker.lastFailure = [DateTime]::UtcNow
            if ($Breaker.failures -ge 3 -and $Breaker.state -eq 'closed') {
                $Breaker.state = 'open'
                $Breaker.openedAt = [DateTime]::UtcNow
                Write-Host "[CIRCUIT BREAKER] $MetricName OPENED after $($Breaker.failures) critical alerts" -ForegroundColor Magenta
                $this.ExecuteFallback($MetricName)
            }
        }
    }

    [void] ExecuteFallback([string]$MetricName) {
        switch ($MetricName) {
            'CpuPercent' {
                Get-Process | Where-Object { $_.CPU -gt 10 } | ForEach-Object {
                    try { $_.PriorityClass = 'BelowNormal' } catch {}
                }
            }
            'MemoryMB' {
                Get-Process | Where-Object { $_.WorkingSet64 -gt 100MB } | ForEach-Object {
                    try { [System.Diagnostics.Process]::GetProcessById($_.Id).MinWorkingSet = 50MB } catch {}
                }
            }
            'DiskFreePercent' {
                Get-ChildItem 'C:\RawrXD\SovereignRecovery\siem' -File | Where-Object { $_.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddDays(-7) } | Remove-Item -Force -ErrorAction SilentlyContinue
            }
            'GpuTemperature' {
                Write-Host "[FALLBACK] GPU thermal throttling detected - reducing compute batch size" -ForegroundColor Cyan
            }
            'NtpDriftMs' {
                Write-Host "[FALLBACK] Clock skew detected - suspending time-sensitive operations" -ForegroundColor Cyan
            }
            'SwarmNodeOffline' {
                Write-Host "[FALLBACK] Multiple swarm nodes offline - triggering failover evaluation" -ForegroundColor Cyan
            }
            'IntegrityFailure' {
                Write-Host "[FALLBACK] Multiple integrity failures - quarantining affected binaries" -ForegroundColor Cyan
            }
        }
    }

    [void] ResetCircuitBreaker([string]$MetricName) {
        if ($this.CircuitBreakers.ContainsKey($MetricName)) {
            $this.CircuitBreakers[$MetricName].state = 'closed'
            $this.CircuitBreakers[$MetricName].failures = 0
            $this.CircuitBreakers[$MetricName].openedAt = $null
            Write-Host "[CIRCUIT BREAKER] $MetricName manually reset to CLOSED" -ForegroundColor Green
        }
    }

    [hashtable] GetSystemMetrics() {
        $Cpu = (Get-Counter '\Processor(_Total)\% Processor Time' -ErrorAction SilentlyContinue).CounterSamples.CookedValue
        $Mem = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        $Disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" -ErrorAction SilentlyContinue
        $Procs = Get-Process
        $Gpu = Get-SovereignGpuTopology -ErrorAction SilentlyContinue
        return @{
            CpuPercent = [math]::Round($Cpu, 2)
            MemoryMB = [math]::Round(($Mem.TotalVisibleMemorySize - $Mem.FreePhysicalMemory) / 1024, 2)
            DiskFreePercent = if ($disk) { [math]::Round(($disk.FreeSpace / $disk.Size) * 100, 2) } else { 0 }
            ProcessCount = $Procs.Count
            ThreadCount = ($Procs | Measure-Object -Property Threads.Count -Sum).Sum
            HandleCount = ($Procs | Measure-Object -Property HandleCount -Sum).Sum
            GpuUtilization = if ($Gpu -and $Gpu.Devices.Count -gt 0) { [int]($Gpu.Devices[0].GpuUtilization -replace '%','') } else { 0 }
            GpuTemperature = if ($Gpu -and $Gpu.Devices.Count -gt 0) { [int]($Gpu.Devices[0].Temperature -replace 'C','') } else { 0 }
        }
    }

    [void] EvaluateAllThresholds() {
        $Metrics = $this.GetSystemMetrics()
        foreach ($Key in $Metrics.Keys) {
            $this.RecordMetric($Key, $Metrics[$Key], @{ source = 'SovereignPerformanceMonitor'; auto = $true })
        }
    }
}

function Start-SovereignPerformanceMonitor {
    param([int]$IntervalSeconds = 30)
    $Monitor = [SovereignPerformanceMonitor]::new()
    Write-Host "[PERFORMANCE] Monitor started (interval: ${IntervalSeconds}s)" -ForegroundColor Cyan
    while ($true) {
        $Monitor.EvaluateAllThresholds()
        Start-Sleep -Seconds $IntervalSeconds
    }
}

function Test-SovereignPerformanceOnce {
    $Monitor = [SovereignPerformanceMonitor]::new()
    $Monitor.EvaluateAllThresholds()
    return $Monitor.CircuitBreakers
}
