# ==============================================================================
# SECTION 22: HIGH-AVAILABILITY CONCURRENT LOCK BYPASS & CLUSTER THREAD GUARD
# ==============================================================================
function Start-SovereignSwarmWatcherNonBlocking {
    param([string]$SwarmRoot = "C:\RawrXD\SwarmTest")

    if (-not (Test-Path $SwarmRoot)) { return }

    $Nodes = Get-ChildItem -Path $SwarmRoot -Directory -ErrorAction SilentlyContinue
    Write-Host "`n[SWARM_BROKER] Initializing decentralized non-blocking notification brokers..." -ForegroundColor Cyan

    foreach ($Node in $Nodes) {
        $NodeName = $Node.Name
        $NodeInbound = Join-Path $Node.FullName "InboundStream"
        $NodeBackup = Join-Path $Node.FullName "Backups"

        if (-not (Test-Path $NodeInbound)) { New-Item -ItemType Directory -Path $NodeInbound -Force | Out-Null }
        if (-not (Test-Path $NodeBackup)) { New-Item -ItemType Directory -Path $NodeBackup -Force | Out-Null }

        $EventID = "Telemetry_" + $NodeName
        if (Get-EventSubscriber -SourceIdentifier $EventID -ErrorAction SilentlyContinue) {
            Unregister-Event -SourceIdentifier $EventID
        }

        $Watcher = New-Object System.IO.FileSystemWatcher
        $Watcher.Path = $NodeInbound
        $Watcher.Filter = "*.txt"
        $Watcher.EnableRaisingEvents = $true

        $Action = {
            $File = $Event.SourceEventArgs.FullPath
            $NodeDir = Split-Path (Split-Path $File -Parent) -Parent
            $CurrentNode = Split-Path $NodeDir -Leaf
            $Raw = ""
            $Retries = 0
            while ($Retries -lt 5) {
                try { $Raw = [System.IO.File]::ReadAllText($File); if ($Raw) { break } }
                catch { $Retries++; Start-Sleep -Milliseconds (100 * $Retries) }
            }
            if ($Raw) {
                $Clean = Get-TelemetryCleanString $Raw
                $Fix = Process-FlashStackResolution $Clean
                $Save = "patch_rec_#" + (Get-Date -Format "yyyyMMdd_HHmmss_fff") + ".ps1"
                ($Clean + $Fix) | Out-File -FilePath (Join-Path $NodeDir "Backups\$Save") -Encoding utf8 -Force
                $Record = [PSCustomObject]@{
                    Node = $CurrentNode
                    TimestampUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss")
                    SourceTruncated = ($Fix.Length -gt 0)
                    Status = "STABLE"
                }
                $Record | Export-Csv -Path (Join-Path $NodeDir "sovereign_health_matrix.csv") -Append -NoTypeInformation -Encoding utf8
            }
            try { Remove-Item -Path $File -Force -ErrorAction SilentlyContinue } catch {}
        }

        Register-ObjectEvent -InputObject $Watcher -EventName "Created" -SourceIdentifier $EventID -Action $Action | Out-Null
        Write-Host "  -> Successfully mounted non-blocking broker for node: $NodeName" -ForegroundColor Gray
    }
    Write-Host "[SWARM_BROKER] Distributed non-blocking cluster fabric online." -ForegroundColor Green
}

Start-SovereignSwarmWatcherNonBlocking -SwarmRoot "C:\RawrXD\SwarmTest"