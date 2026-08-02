# C:\RawrXD\SovereignRecovery\hardening\Invoke-SovereignSyntheticAudit.ps1
# Purpose: Deliberately feeds corrupted, out-of-bounds, and schema-violating
#          payloads to verify that SovereignIntegrationSchema validation
#          consistently rejects them without execution leakage.
# Requires: None (self-contained, safe to run)

param(
    [switch]$VerboseOutput,
    [string]$ReportPath = 'C:\\RawrXD\\SovereignRecovery\\hardening\\synthetic_audit_report.json'
)

$ErrorActionPreference = 'Continue'

# ─── Load Schema Validator ────────────────────────────────────────────
$SchemaPath = Join-Path (Split-Path $PSCommandPath) '..' 'SovereignIntegrationSchema.ps1'
if (-not (Test-Path $SchemaPath)) {
    throw "SovereignIntegrationSchema.ps1 not found at $SchemaPath"
}
. $SchemaPath

# ─── Test Case Definitions ──────────────────────────────────────────
$TestCases = @(
    # ── PeIntegrityAudit Tests ──
    @{
        name = 'PE_MissingRequired_Status'
        schema = 'PeIntegrityAudit'
        payload = @{ Path = 'C:\\test.exe'; Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); ValidPE = $true }
        expectedValid = $false
        expectedErrors = @('Missing required field: Status')
    },
    @{
        name = 'PE_InvalidEnum_Status'
        schema = 'PeIntegrityAudit'
        payload = @{ Path = 'C:\\test.exe'; Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); ValidPE = $true; Status = 'COMPROMISED' }
        expectedValid = $false
        expectedErrors = @('Status value')
    },
    @{
        name = 'PE_InvalidPathPattern'
        schema = 'PeIntegrityAudit'
        payload = @{ Path = '\\network\\share\\test.exe'; Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); ValidPE = $true; Status = 'INTEGRITY_VERIFIED' }
        expectedValid = $false
        expectedErrors = @('Path value')
    },
    @{
        name = 'PE_TimestampTooEarly'
        schema = 'PeIntegrityAudit'
        payload = @{ Path = 'C:\\test.exe'; Timestamp = 1000000000; ValidPE = $true; Status = 'INTEGRITY_VERIFIED' }
        expectedValid = $false
        expectedErrors = @('Timestamp value')
    },
    @{
        name = 'PE_ValidPayload'
        schema = 'PeIntegrityAudit'
        payload = @{ Path = 'C:\\RawrXD\\bin\\RawrXD_IDE.exe'; Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); ValidPE = $true; Status = 'INTEGRITY_VERIFIED'; Architecture = 'x64_PE32+'; SizeOfImage = 4194304; FileLength = 2097152 }
        expectedValid = $true
        expectedErrors = @()
    },

    # ── ServerBackendTelemetry Tests ──
    @{
        name = 'TEL_MissingRequired_pid'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'T1'; level = 'INFO'; message = 'test'; node = 'N1'; id = 'a1b2c3d4e5f67890'; version = '2.1.0' }
        expectedValid = $false
        expectedErrors = @('Missing required field: pid')
    },
    @{
        name = 'TEL_InvalidLevel'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'T1'; level = 'TRACE'; message = 'test'; node = 'N1'; id = 'a1b2c3d4e5f67890'; version = '2.1.0'; pid = 1234 }
        expectedValid = $false
        expectedErrors = @('level value')
    },
    @{
        name = 'TEL_InvalidIdPattern'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'T1'; level = 'INFO'; message = 'test'; node = 'N1'; id = 'not-hex-id'; version = '2.1.0'; pid = 1234 }
        expectedValid = $false
        expectedErrors = @('id value')
    },
    @{
        name = 'TEL_InvalidVersionPattern'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'T1'; level = 'INFO'; message = 'test'; node = 'N1'; id = 'a1b2c3d4e5f67890'; version = 'v2.1'; pid = 1234 }
        expectedValid = $false
        expectedErrors = @('version value')
    },
    @{
        name = 'TEL_ValidPayload'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'RAWRXD-PROD-01'; level = 'INFO'; message = 'PE integrity audit completed'; node = 'RAWRXD-PROD-01'; id = 'a1b2c3d4e5f67890'; version = '2.1.0'; pid = 12345; context = @{ binaryPath = 'C:\\RawrXD\\bin\\RawrXD_IDE.exe'; status = 'INTEGRITY_VERIFIED' }; sessionId = 'sess_20260801_173500'; sourceModule = 'SovereignPeIntegrityChecker'; latencyMs = 47; schemaVersion = '2.1' }
        expectedValid = $true
        expectedErrors = @()
    },

    # ── GpuTopologyReport Tests ──
    @{
        name = 'GPU_MissingDevices'
        schema = 'GpuTopologyReport'
        payload = @{ Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
        expectedValid = $false
        expectedErrors = @('Missing required field: Devices')
    },
    @{
        name = 'GPU_InvalidVramFormat'
        schema = 'GpuTopologyReport'
        payload = @{ Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); Devices = @(@{ Device = 'TestGPU'; TotalVram = '32GB'; Status = 'HEALTHY' }) }
        expectedValid = $false
        expectedErrors = @('TotalVram value')
    },
    @{
        name = 'GPU_InvalidTemperatureFormat'
        schema = 'GpuTopologyReport'
        payload = @{ Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); Devices = @(@{ Device = 'TestGPU'; TotalVram = '32768MB'; AllocatedVram = '4915MB'; FreeVram = '27853MB'; GpuUtilization = '45%'; Temperature = '65F'; Status = 'HEALTHY' }) }
        expectedValid = $false
        expectedErrors = @('Temperature value')
    },
    @{
        name = 'GPU_ValidPayload'
        schema = 'GpuTopologyReport'
        payload = @{ Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); Devices = @(@{ Device = 'Radeon AI Pro R9700'; TotalVram = '32768MB'; AllocatedVram = '4915MB'; FreeVram = '27853MB'; GpuUtilization = '45%'; Temperature = '65C'; Status = 'HEALTHY' }) }
        expectedValid = $true
        expectedErrors = @()
    },

    # ── Edge Cases ──
    @{
        name = 'EDGE_NullPayload'
        schema = 'PeIntegrityAudit'
        payload = @{}
        expectedValid = $false
        expectedErrors = @('Missing required field')
    },
    @{
        name = 'EDGE_ExtraFieldsIgnored'
        schema = 'PeIntegrityAudit'
        payload = @{ Path = 'C:\\test.exe'; Timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); ValidPE = $true; Status = 'INTEGRITY_VERIFIED'; ExtraField = 'ignored'; AnotherExtra = 123 }
        expectedValid = $true
        expectedErrors = @()
    },
    @{
        name = 'EDGE_UnicodeInMessage'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'T1'; level = 'INFO'; message = 'Unicode test: αβγ 中文 🚀'; node = 'N1'; id = 'a1b2c3d4e5f67890'; version = '2.1.0'; pid = 1234 }
        expectedValid = $true
        expectedErrors = @()
    },
    @{
        name = 'EDGE_LargeContextObject'
        schema = 'ServerBackendTelemetry'
        payload = @{ timestamp = [DateTime]::UtcNow.ToString('o'); tenant = 'T1'; level = 'INFO'; message = 'test'; node = 'N1'; id = 'a1b2c3d4e5f67890'; version = '2.1.0'; pid = 1234; context = @{ a=1;b=2;c=3;d=4;e=5;f=6;g=7;h=8;i=9;j=10;k=11;l=12;m=13;n=14;o=15;p=16;q=17;r=18;s=19;t=20;u=21;v=22;w=23;x=24;y=25;z=26;aa=27;bb=28;cc=29;dd=30;ee=31;ff=32;gg=33;hh=34 } }
        expectedValid = $true
        expectedErrors = @()
    }
)

# ─── Execute Tests ──────────────────────────────────────────────────
$Results = @()
$Passed = 0
$Failed = 0

foreach ($Test in $TestCases) {
    $Validation = Test-SovereignSchema -Data $Test.payload -SchemaName $Test.schema
    $Success = $Validation.valid -eq $Test.expectedValid
    if (-not $Success) {
        $Failed++
    } else {
        $Passed++
    }

    $Result = @{
        testName = $Test.name
        schema = $Test.schema
        expectedValid = $Test.expectedValid
        actualValid = $Validation.valid
        passed = $Success
        errors = $Validation.errors
        timestamp = [DateTime]::UtcNow.ToString('o')
    }
    $Results += $Result

    if ($VerboseOutput) {
        $Color = if ($Success) { 'Green' } else { 'Red' }
        Write-Host "[$($Test.schema)] $($Test.name): $(if ($Success) { 'PASS' } else { 'FAIL' })" -ForegroundColor $Color
        if (-not $Success) {
            Write-Host "  Expected valid=$($Test.expectedValid), got valid=$($Validation.valid)" -ForegroundColor Yellow
            Write-Host "  Errors: $($Validation.errors -join '; ')" -ForegroundColor Yellow
        }
    }
}

# ─── Summary ────────────────────────────────────────────────────────
$Summary = @{
    totalTests = $TestCases.Count
    passed = $Passed
    failed = $Failed
    passRate = [math]::Round(($Passed / $TestCases.Count) * 100, 2)
    timestamp = [DateTime]::UtcNow.ToString('o')
    results = $Results
}

Write-Host "`n[SYNTHETIC AUDIT] Complete: $Passed/$($TestCases.Count) passed ($($Summary.passRate)%)" -ForegroundColor $(if ($Failed -eq 0) { 'Green' } else { 'Yellow' })

# ─── Persist Report ───────────────────────────────────────────────────
$Summary | ConvertTo-Json -Depth 10 | Set-Content $ReportPath -Encoding UTF8 -Force
Write-Host "[SYNTHETIC AUDIT] Report written to: $ReportPath" -ForegroundColor Cyan

# ─── Exit Code ────────────────────────────────────────────────────────
if ($Failed -gt 0) {
    exit 1
} else {
    exit 0
}
