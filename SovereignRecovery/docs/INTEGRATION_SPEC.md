# C:\RawrXD\SovereignRecovery\docs\INTEGRATION_SPEC.md
# SovereignRecovery Framework — Formal Integration Specification
# Version: 2.1.0 | Date: 2026-08-01

---

## 1. ServerBackendTelemetry Schema (v2.1.0)

### 1.1 Purpose
Defines the strict JSON contract for all telemetry payloads ingested by `SovereignServerBackend.ps1` via the `/telemetry` POST endpoint. Any payload failing schema validation receives HTTP 422 with detailed error enumeration.

### 1.2 Required Fields

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `timestamp` | string | ISO 8601 format (`YYYY-MM-DDTHH:mm:ss.fffZ`) | UTC event generation time |
| `tenant` | string | minLength: 1, maxLength: 64 | Logical isolation boundary (defaults to `$env:COMPUTERNAME`) |
| `level` | string | enum: `INFO`, `WARN`, `ERROR`, `CRITICAL`, `DEBUG` | Severity classification |
| `message` | string | minLength: 1, maxLength: 4096 | Human-readable event description |
| `node` | string | minLength: 1, maxLength: 64 | Originating host identifier |
| `id` | string | pattern: `^[a-f0-9]{16}$` | Deterministic 16-char hex event ID (LCG-derived) |
| `version` | string | pattern: `^\d+\.\d+\.\d+$` | Framework version emitting the event |
| `pid` | integer | minimum: 0, maximum: 2147483647 | Process ID of the emitting PowerShell host |

### 1.3 Optional Fields

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `context` | object | maxDepth: 5, maxKeys: 32 | Arbitrary key-value telemetry context |
| `sessionId` | string | pattern: `^[a-zA-Z0-9_-]{8,64}$` | Correlation ID for distributed tracing |
| `sourceModule` | string | maxLength: 128 | Fully-qualified module name (e.g., `SovereignPeIntegrityChecker`) |
| `latencyMs` | integer | minimum: 0 | End-to-end processing latency in milliseconds |
| `schemaVersion` | string | pattern: `^\d+\.\d+$` | Schema revision against which payload was validated |

### 1.4 Example Valid Payload

```json
{
  "timestamp": "2026-08-01T17:35:34.123Z",
  "tenant": "RAWRXD-PROD-01",
  "level": "INFO",
  "message": "PE integrity audit completed",
  "node": "RAWRXD-PROD-01",
  "id": "a1b2c3d4e5f67890",
  "version": "2.1.0",
  "pid": 12345,
  "context": {
    "binaryPath": "C:\\RawrXD\\bin\\RawrXD_IDE.exe",
    "architecture": "x64_PE32+",
    "status": "INTEGRITY_VERIFIED",
    "durationMs": 47
  },
  "sessionId": "sess_20260801_173500",
  "sourceModule": "SovereignPeIntegrityChecker",
  "latencyMs": 47,
  "schemaVersion": "2.1"
}
```

### 1.5 Validation Failure Response (HTTP 422)

```json
{
  "success": false,
  "error": "Schema validation failed",
  "details": [
    "Field 'timestamp' does not match ISO 8601 pattern",
    "Field 'level' value 'TRACE' not in allowed enum",
    "Missing required field: 'node'"
  ],
  "rejectedAt": "2026-08-01T17:35:34.456Z",
  "schemaVersion": "2.1.0"
}
```

---

## 2. PeIntegrityAudit Schema (v2.1.0)

### 2.1 Required Fields

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `Path` | string | pattern: `^[A-Za-z]:\\.*\.(exe\|dll\|sys)$` | Absolute path to audited binary |
| `Timestamp` | integer | minimum: 1609459200 | Unix epoch seconds of audit completion |
| `ValidPE` | boolean | — | Whether DOS/PE signatures validated |
| `Status` | string | enum: `INTEGRITY_VERIFIED`, `CORRUPTED_HEADERS`, `TAMPERED_OR_NON_PE` | Audit disposition |

### 2.2 Optional Fields

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `Architecture` | string | enum: `x64_PE32+`, `x86_PE32`, `UNKNOWN` | Target architecture from optional header magic |
| `SizeOfImage` | integer | minimum: 0 | Virtual memory image size from PE header |
| `FileLength` | integer | minimum: 0 | On-disk file size in bytes |
| `MachineHex` | string | pattern: `^0x[0-9A-F]{4}$` | COFF machine type (e.g., `0x8664` for AMD64) |
| `HashSHA256` | string | pattern: `^[A-Fa-f0-9]{64}$` | SHA-256 digest of the binary |

---

## 3. GpuTopologyReport Schema (v2.1.0)

### 3.1 Required Fields

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `Timestamp` | integer | minimum: 0 | Unix epoch seconds of snapshot |
| `Devices` | array | minItems: 1 | Discovered GPU device profiles |

### 3.2 Device Object Schema (per-element)

| Field | Type | Constraints | Description |
|-------|------|-------------|-------------|
| `Device` | string | minLength: 1 | Adapter name from WMI |
| `Status` | string | enum: `HEALTHY`, `THERMAL_THROTTLE`, `SATURATED`, `LOW_MEMORY`, `NO_HARDWARE` | Computed health state |
| `TotalVram` | string | pattern: `^\d+MB$` | Total adapter RAM |
| `AllocatedVram` | string | pattern: `^\d+MB$` | Estimated allocated VRAM |
| `FreeVram` | string | pattern: `^\d+MB$` | Computed free VRAM |
| `GpuUtilization` | string | pattern: `^\d+%$` | Average engine utilization |
| `Temperature` | string | pattern: `^\d+C$` | Thermal reading in Celsius |

---

## 4. Inter-Module Data Flow Diagram

```
┌─────────────────────────┐     ┌─────────────────────────┐
│ SovereignPeIntegrity    │────▶│ PeIntegrityAudit schema │────▶ UDP beacon ──▶ ReportGenerator
│ Checker.ps1             │     │ validation              │
└─────────────────────────┘     └─────────────────────────┘

┌─────────────────────────┐     ┌─────────────────────────┐
│ SovereignGpuTelemetry   │────▶│ GpuTopologyReport schema │────▶ PerformanceAlerts
│ Collector.ps1           │     │ validation              │     │ circuit breaker
└─────────────────────────┘     └─────────────────────────┘     └────▶ Dashboard

┌─────────────────────────┐     ┌─────────────────────────┐
│ SovereignServerBackend  │◄────│ ServerBackendTelemetry  │◄──── RawrZ / Agents
│ /telemetry POST         │     │ schema validation       │
└─────────────────────────┘     └─────────────────────────┘
         │
         ▼
    SIEM ingest (JSON/CEF/Syslog)

┌─────────────────────────┐     ┌─────────────────────────┐
│ harness.ps1             │────▶│ Invoke-ModuleValidation │────▶ health.json
│ Invoke-HealthCheckSuite │     │ + schema + perf monitor │
└─────────────────────────┘     └─────────────────────────┘
```

---

## 5. Circuit Breaker Threshold Reference

| Metric | Warning | Critical | Window (s) | Fallback Action |
|--------|---------|----------|------------|-----------------|
| `CpuPercent` | 70% | 90% | 60 | Reduce process priorities to BelowNormal |
| `MemoryMB` | 1536 | 3072 | 60 | Clamp MinWorkingSet to 50MB for large processes |
| `DiskFreePercent` | 20% | 10% | 300 | Rotate SIEM logs older than 7 days |
| `GpuUtilization` | 80% | 95% | 30 | Reduce compute batch size |
| `GpuTemperature` | 75°C | 85°C | 30 | Thermal throttle notification |
| `NtpDriftMs` | 100ms | 500ms | 60 | Suspend time-sensitive operations |
| `ProcessCount` | 300 | 500 | 120 | Alert only |
| `ThreadCount` | 2000 | 4000 | 120 | Alert only |
| `HandleCount` | 50000 | 100000 | 120 | Alert only |
| `PipelineLatencyMs` | 500 | 2000 | 30 | Alert only |
| `SwarmNodeOffline` | 1 | 3 | 60 | Trigger failover evaluation |
| `IntegrityFailure` | 1 | 5 | 300 | Quarantine affected binaries |

---

## 6. Change Log

| Version | Date | Changes |
|---------|------|---------|
| 2.0.0 | 2026-07-28 | Initial schema definitions |
| 2.1.0 | 2026-08-01 | Added `sessionId`, `sourceModule`, `latencyMs`, `schemaVersion` to ServerBackendTelemetry; added `HashSHA256` to PeIntegrityAudit; added circuit breaker threshold table |
