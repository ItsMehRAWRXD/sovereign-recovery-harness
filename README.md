# Sovereign Recovery Harness
## Zero-Dependency Self-Healing Automation Runtime

### Quick Start

```powershell
# 1. Bootstrap the environment (run as Administrator)
.\SovereignBootstrap.ps1 -StartServices

# 2. Check swarm status
.\SovereignCli.ps1 -Command nodes

# 3. Ingest a script into NODE-01
.\SovereignCli.ps1 -Command ingest -NodeId NODE-01 -ScriptPath C:\path\to\script.ps1

# 4. View telemetry
.\SovereignCli.ps1 -Command telemetry -NodeId NODE-01

# 5. Run health check
.\SovereignCli.ps1 -Command health
```

### Architecture

```
SovereignEngine.ps1          # Core AST parser, healer, security gate, sandbox executor
SovereignNodeAgent.ps1         # Per-node FileSystemWatcher + telemetry CSV logger
SovereignServerBackend.ps1     # REST API (status, ingest, telemetry, shutdown)
SovereignCli.ps1               # Command-line interface to the REST API
SovereignOneClick.ps1          # One-command swarm launcher
SovereignBootstrap.ps1         # First-time environment provisioning
SovereignTestSuite.ps1         # Unit/integration tests for SovereignEngine
Sovereign.psm1                 # PowerShell module loader
```

### REST API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | /status | Swarm summary or per-node status |
| GET | /telemetry?node=NODE-01 | CSV telemetry for a node |
| POST | /ingest | Queue a script for execution |
| POST | /shutdown | Stop the backend |

### Node Directory Layout

```
C:\RawrXD\SwarmTest\NODE-01\
  InboundStream\   # Drop .ps1 files here
  Backups\         # Auto-archived payloads
  Logs\            # telemetry.csv
  Outbox\           # Successful execution outputs
  Errors\           # Failed execution error logs
```

### Security

- AST-driven security gate blocks `Invoke-Expression`, `iex`, `Start-Process`, `net`, `useradd`
- All execution runs inside isolated RunspacePool (1-5 threads)
- No external network dependencies — fully air-gapped

### VS Code Extension

Located in `SovereignCopilot/`. Install via:

```bash
cd SovereignCopilot
code --install-extension .
```

Provides real-time AST-based healing on save with zero network calls.

### Testing

```powershell
.\SovereignTestSuite.ps1 -Verbose
```

### Teardown

```powershell
.\SovereignTeardown.ps1
```

---
*Sovereign Recovery Harness — Confidential Enterprise Asset*
