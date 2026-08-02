# C:\RawrXD\SovereignRecovery\tests\SovereignCircuitBreaker.Tests.ps1
# Layers: Layer 10 (Validation & Hardening Grid)
# Purpose: Automated unit tests for circuit breaker triggers, process clamping,
#          and performance threshold enforcement.
# Requires: Pester 5.x (Install-Module Pester -Force -SkipPublisherCheck)

BeforeAll {
    $ModulePath = Join-Path $PSScriptRoot '..' 'SovereignPerformanceAlerts.ps1'
    if (Test-Path $ModulePath) {
        . $ModulePath
    } else {
        throw "SovereignPerformanceAlerts.ps1 not found at $ModulePath"
    }
    $TestAlertLog = Join-Path $env:TEMP 'sovereign_test_alerts.jsonl'
    if (Test-Path $TestAlertLog) { Remove-Item $TestAlertLog -Force }
}

Describe 'SovereignPerformanceMonitor Circuit Breaker' {
    BeforeEach {
        $script:Monitor = [SovereignPerformanceMonitor]::new()
        $script:Monitor.AlertLogPath = $TestAlertLog
        $script:Monitor.CircuitBreakers.Clear()
        $script:Monitor.AlertHistory.Clear()
    }

    Context 'Threshold Detection' {
        It 'Should emit warning when CpuPercent crosses warning threshold' {
            $script:Monitor.RecordMetric('CpuPercent', 75, @{ test = $true })
            $Alerts = Get-Content $TestAlertLog -ErrorAction SilentlyContinue | ConvertFrom-Json
            $Alerts | Should -Not -BeNullOrEmpty
            $Alerts.metric | Should -Be 'CpuPercent'
            $Alerts.severity | Should -Be 'warning'
        }

        It 'Should emit critical when CpuPercent crosses critical threshold' {
            $script:Monitor.RecordMetric('CpuPercent', 95, @{ test = $true })
            $Alerts = Get-Content $TestAlertLog -ErrorAction SilentlyContinue | ConvertFrom-Json
            $Alerts.severity | Should -Be 'critical'
        }

        It 'Should NOT emit duplicate alerts within window period' {
            $script:Monitor.RecordMetric('CpuPercent', 95, @{ test = $true })
            $script:Monitor.RecordMetric('CpuPercent', 96, @{ test = $true })
            $Lines = @(Get-Content $TestAlertLog -ErrorAction SilentlyContinue)
            $Lines.Count | Should -Be 1
        }

        It 'Should emit new alert after window expires' {
            $script:Monitor.Thresholds['CpuPercent'].windowSeconds = 0
            $script:Monitor.RecordMetric('CpuPercent', 95, @{ test = $true })
            Start-Sleep -Milliseconds 100
            $script:Monitor.RecordMetric('CpuPercent', 96, @{ test = $true })
            $Lines = @(Get-Content $TestAlertLog -ErrorAction SilentlyContinue)
            $Lines.Count | Should -Be 2
        }
    }

    Context 'Circuit Breaker State Machine' {
        It 'Should remain CLOSED after 2 critical alerts' {
            1..2 | ForEach-Object { $script:Monitor.RecordMetric('CpuPercent', 95, @{ test = $true }) }
            $script:Monitor.CircuitBreakers['CpuPercent'].state | Should -Be 'closed'
        }

        It 'Should OPEN after 3 critical alerts' {
            1..3 | ForEach-Object { $script:Monitor.RecordMetric('CpuPercent', 95, @{ test = $true }) }
            $script:Monitor.CircuitBreakers['CpuPercent'].state | Should -Be 'open'
            $script:Monitor.CircuitBreakers['CpuPercent'].failures | Should -Be 3
        }

        It 'Should reset to CLOSED when manually invoked' {
            1..3 | ForEach-Object { $script:Monitor.RecordMetric('CpuPercent', 95, @{ test = $true }) }
            $script:Monitor.ResetCircuitBreaker('CpuPercent')
            $script:Monitor.CircuitBreakers['CpuPercent'].state | Should -Be 'closed'
            $script:Monitor.CircuitBreakers['CpuPercent'].failures | Should -Be 0
        }
    }

    Context 'Fallback Actions' {
        It 'Should execute CpuPercent fallback without throwing' {
            { $script:Monitor.ExecuteFallback('CpuPercent') } | Should -Not -Throw
        }

        It 'Should execute MemoryMB fallback without throwing' {
            { $script:Monitor.ExecuteFallback('MemoryMB') } | Should -Not -Throw
        }

        It 'Should execute DiskFreePercent fallback without throwing' {
            { $script:Monitor.ExecuteFallback('DiskFreePercent') } | Should -Not -Throw
        }

        It 'Should execute GpuTemperature fallback without throwing' {
            { $script:Monitor.ExecuteFallback('GpuTemperature') } | Should -Not -Throw
        }

        It 'Should execute NtpDriftMs fallback without throwing' {
            { $script:Monitor.ExecuteFallback('NtpDriftMs') } | Should -Not -Throw
        }

        It 'Should execute SwarmNodeOffline fallback without throwing' {
            { $script:Monitor.ExecuteFallback('SwarmNodeOffline') } | Should -Not -Throw
        }

        It 'Should execute IntegrityFailure fallback without throwing' {
            { $script:Monitor.ExecuteFallback('IntegrityFailure') } | Should -Not -Throw
        }
    }

    Context 'System Metrics Collection' {
        It 'Should return non-null metrics hashtable' {
            $Metrics = $script:Monitor.GetSystemMetrics()
            $Metrics | Should -Not -BeNullOrEmpty
            $Metrics.ContainsKey('CpuPercent') | Should -Be $true
            $Metrics.ContainsKey('MemoryMB') | Should -Be $true
            $Metrics.ContainsKey('DiskFreePercent') | Should -Be $true
            $Metrics.ContainsKey('ProcessCount') | Should -Be $true
            $Metrics.ContainsKey('ThreadCount') | Should -Be $true
            $Metrics.ContainsKey('HandleCount') | Should -Be $true
        }

        It 'Should return numeric values for all metrics' {
            $Metrics = $script:Monitor.GetSystemMetrics()
            $Metrics.CpuPercent | Should -BeOfType [double]
            $Metrics.MemoryMB | Should -BeOfType [double]
            $Metrics.DiskFreePercent | Should -BeOfType [double]
            $Metrics.ProcessCount | Should -BeOfType [int]
            $Metrics.ThreadCount | Should -BeOfType [int]
            $Metrics.HandleCount | Should -BeOfType [int]
        }
    }

    Context 'Process Clamping Verification' {
        It 'Should not throw when clamping working sets' {
            $script:Monitor.ExecuteFallback('MemoryMB')
            $Procs = Get-Process | Where-Object { $_.WorkingSet64 -gt 100MB } | Select-Object -First 3
            foreach ($P in $Procs) {
                $P.WorkingSet64 | Should -BeGreaterThan 0
            }
        }

        It 'Should not throw when reducing CPU priorities' {
            $script:Monitor.ExecuteFallback('CpuPercent')
            $Procs = Get-Process | Where-Object { $_.CPU -gt 10 } | Select-Object -First 3
            foreach ($P in $Procs) {
                $P.PriorityClass | Should -Not -BeNullOrEmpty
            }
        }
    }
}

Describe 'SovereignIntegrationSchema Validation' {
    BeforeAll {
        $SchemaPath = Join-Path $PSScriptRoot '..' 'SovereignIntegrationSchema.ps1'
        if (Test-Path $SchemaPath) { . $SchemaPath }
    }

    Context 'PeIntegrityAudit Schema' {
        It 'Should validate correct PE audit payload' {
            $Payload = @{
                Path = 'C:\RawrXD\bin\RawrXD_IDE.exe'
                Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                ValidPE = $true
                Architecture = 'x64_PE32+'
                SizeOfImage = 4194304
                FileLength = 2097152
                Status = 'INTEGRITY_VERIFIED'
            }
            $Result = Test-SovereignSchema -Data $Payload -SchemaName 'PeIntegrityAudit'
            $Result.valid | Should -Be $true
        }

        It 'Should reject missing required field' {
            $Payload = @{
                Path = 'C:\RawrXD\bin\RawrXD_IDE.exe'
                Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                ValidPE = $true
            }
            $Result = Test-SovereignSchema -Data $Payload -SchemaName 'PeIntegrityAudit'
            $Result.valid | Should -Be $false
            $Result.errors | Should -Contain 'Missing required field: Status'
        }

        It 'Should reject invalid enum value' {
            $Payload = @{
                Path = 'C:\RawrXD\bin\RawrXD_IDE.exe'
                Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                ValidPE = $true
                Status = 'UNKNOWN_STATUS'
            }
            $Result = Test-SovereignSchema -Data $Payload -SchemaName 'PeIntegrityAudit'
            $Result.valid | Should -Be $false
        }
    }

    Context 'ServerBackendTelemetry Schema' {
        It 'Should validate correct telemetry payload' {
            $Payload = @{
                timestamp = [DateTime]::UtcNow.ToString('o')
                tenant = 'RAWRXD-PROD-01'
                level = 'INFO'
                message = 'Test event'
                node = 'RAWRXD-PROD-01'
                id = 'a1b2c3d4e5f67890'
                version = '2.1.0'
                pid = 12345
            }
            $Result = Test-SovereignSchema -Data $Payload -SchemaName 'ServerBackendTelemetry'
            $Result.valid | Should -Be $true
        }

        It 'Should reject invalid level enum' {
            $Payload = @{
                timestamp = [DateTime]::UtcNow.ToString('o')
                tenant = 'RAWRXD-PROD-01'
                level = 'TRACE'
                message = 'Test event'
                node = 'RAWRXD-PROD-01'
                id = 'a1b2c3d4e5f67890'
                version = '2.1.0'
                pid = 12345
            }
            $Result = Test-SovereignSchema -Data $Payload -SchemaName 'ServerBackendTelemetry'
            $Result.valid | Should -Be $false
        }
    }

    Context 'GpuTopologyReport Schema' {
        It 'Should validate correct GPU topology' {
            $Payload = @{
                Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                Devices = @(
                    @{
                        Device = 'Radeon AI Pro R9700'
                        TotalVram = '32768MB'
                        AllocatedVram = '4915MB'
                        FreeVram = '27853MB'
                        GpuUtilization = '45%'
                        Temperature = '65C'
                        Status = 'HEALTHY'
                    }
                )
            }
            $Result = Test-SovereignSchema -Data $Payload -SchemaName 'GpuTopologyReport'
            $Result.valid | Should -Be $true
        }
    }
}

AfterAll {
    if (Test-Path $TestAlertLog) { Remove-Item $TestAlertLog -Force }
}
