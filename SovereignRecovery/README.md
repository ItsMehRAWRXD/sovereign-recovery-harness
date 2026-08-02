# Sovereign Recovery Harness v2.0

Zero-dependency PowerShell 7 framework for autonomous system recovery,
monitoring, and orchestration.

## Quick Start

```powershell
# One-click deploy
.\SovereignOneClick.ps1

# Or manual
.\SovereignInstaller.ps1
.\SovereignMain.ps1 start
```

## Architecture

| Layer | Modules |
|-------|---------|
| Entry | SovereignMain, SovereignOneClick, SovereignCli, SovereignInstaller |
| Monitoring | HealthCheck, Heartbeat, MetricsCollector, Dashboard, AnomalyDetector |
| Reliability | CircuitBreaker, RateLimiter, FailoverManager, Watchdog, AutoScaler |
| Data | BackupEngine, ReplicationEngine, ArchiveManager, StorageEngine |
| Security | CryptoVault, IdentityProvider, SessionManager, PolicyEngine |
| Coordination | ClusterManager, SwarmOrchestrator, NodeRegistry, EventBus |
| Networking | ServerBackend, ApiGateway, WebSocketBridge, LoadBalancer |
| Operations | PatchManager, MigrationEngine, ConfigManager, Diagnostics |

## Endpoints

- Dashboard: http://localhost:8080
- API: http://localhost:8080/api/status
- Metrics: http://localhost:9090/metrics
- Telemetry Sink: http://localhost:8081/ingest

## Files

63 PowerShell modules totaling ~200KB of source.
