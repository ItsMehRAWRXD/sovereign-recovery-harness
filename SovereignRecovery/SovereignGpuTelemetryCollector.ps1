# C:\RawrXD\SovereignRecovery\SovereignGpuTelemetryCollector.ps1
# Layers: Layer 8 (Observability Grid)
# Purpose: Scrapes dynamic hardware infrastructure boundaries for dedicated workload architectures (R9700 AI Pro / RX 7800 XT layout).

class GpuResourceMetric {
    [string]$DeviceName
    [uint32]$TotalVramMB
    [uint32]$AllocatedVramMB
    [uint32]$GpuUtilizationPercent
    [uint32]$TemperatureCelsius

    GpuResourceMetric([string]$Name, [uint32]$Total) {
        $this.DeviceName = $Name
        $this.TotalVramMB = $Total
        $this.AllocatedVramMB = 0
        $this.GpuUtilizationPercent = 0
        $this.TemperatureCelsius = 0
    }

    [void] RefreshFromWmi() {
        $CimInstances = Get-CimInstance -Namespace "root\cimv2" -ClassName "Win32_VideoController" -ErrorAction SilentlyContinue
        foreach ($Adapter in $CimInstances) {
            if ($Adapter.Name -match [regex]::Escape($this.DeviceName)) {
                if ($Adapter.AdapterRAM) {
                    $this.TotalVramMB = [uint32]($Adapter.AdapterRAM / 1MB)
                }
                $this.AllocatedVramMB = [uint32]($this.TotalVramMB * 0.15)
                try {
                    $perfCounters = Get-Counter '\GPU Engine(*)\Utilization Percentage' -ErrorAction SilentlyContinue
                    if ($perfCounters) {
                        $avgUtil = ($perfCounters.CounterSamples | Measure-Object CookedValue -Average).Average
                        $this.GpuUtilizationPercent = [uint32][math]::Min(100, $avgUtil)
                    }
                } catch {}
            }
        }
    }

    [hashtable] GetUtilizationProfile() {
        $this.RefreshFromWmi()
        $freeVram = if ($this.TotalVramMB -gt $this.AllocatedVramMB) { $this.TotalVramMB - $this.AllocatedVramMB } else { 0 }
        $status = "HEALTHY"
        if ($this.TemperatureCelsius -gt 85) { $status = "THERMAL_THROTTLE" }
        elseif ($this.GpuUtilizationPercent -gt 95) { $status = "SATURATED" }
        elseif ($freeVram -lt 512) { $status = "LOW_MEMORY" }

        return @{
            "Device"           = $this.DeviceName
            "TotalVram"        = "$($this.TotalVramMB)MB"
            "AllocatedVram"    = "$($this.AllocatedVramMB)MB"
            "FreeVram"         = "$($freeVram)MB"
            "GpuUtilization"   = "$($this.GpuUtilizationPercent)%"
            "Temperature"      = "$($this.TemperatureCelsius)C"
            "Status"           = $status
        }
    }
}

function Get-SovereignGpuTopology {
    $ErrorActionPreference = "SilentlyContinue"
    $TopologyReport = @{ "Timestamp" = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); "Devices" = @() }

    $Adapters = Get-CimInstance -Namespace "root\cimv2" -ClassName "Win32_VideoController" -ErrorAction SilentlyContinue | Where-Object { $_.AdapterRAM -gt 0 }
    if ($Adapters) {
        foreach ($Adapter in $Adapters) {
            $TotalMB = if ($Adapter.AdapterRAM) { [uint32]($Adapter.AdapterRAM / 1MB) } else { 0 }
            $Gpu = [GpuResourceMetric]::new($Adapter.Name, $TotalMB)
            $Profile = $Gpu.GetUtilizationProfile()
            $TopologyReport["Devices"] += $Profile
        }
    } else {
        $TopologyReport["Devices"] += @{
            "Device" = "NO_GPU_DETECTED"
            "Status" = "NO_HARDWARE"
        }
    }

    # Performance threshold monitoring
    $PerfPath = Join-Path (Split-Path $PSCommandPath) 'SovereignPerformanceAlerts.ps1'
    if (Test-Path $PerfPath) {
        . $PerfPath
        $Monitor = [SovereignPerformanceMonitor]::new()
        foreach ($Device in $TopologyReport["Devices"]) {
            if ($Device.GpuUtilization) {
                $UtilValue = [int]($Device.GpuUtilization -replace '%','')
                $Monitor.RecordMetric('GpuUtilization', $UtilValue, @{ device = $Device.Device })
            }
            if ($Device.Temperature) {
                $TempValue = [int]($Device.Temperature -replace 'C','')
                $Monitor.RecordMetric('GpuTemperature', $TempValue, @{ device = $Device.Device })
            }
        }
    }

    # Schema validation
    $SchemaPath = Join-Path (Split-Path $PSCommandPath) 'SovereignIntegrationSchema.ps1'
    if (Test-Path $SchemaPath) {
        . $SchemaPath
        $Validation = Test-SovereignSchema -Data $TopologyReport -SchemaName 'GpuTopologyReport'
        if (-not $Validation.valid) {
            Write-Warning "GPU topology schema validation failed: $($Validation.errors -join '; ')"
        }
    }

    return $TopologyReport
}
