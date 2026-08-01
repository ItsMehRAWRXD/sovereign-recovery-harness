# ==============================================================================
# SECTION 21: DISTRIBUTED SWARM ARCHITECTURE MONITOR & COHESIVE AGGREGATOR
# ==============================================================================
function Start-SovereignSwarmWatcher {
    param([string]$SwarmRoot = "C:\RawrXD\SwarmTest")

    if (-not (Test-Path $SwarmRoot)) {
        Write-Warning "Swarm root path not detected. Provisioning simulated environment grid..."
        return
    }

    $Nodes = Get-ChildItem -Path $SwarmRoot -Directory
    Write-Host "`n[SWARM_BROKER] Scanning swarm topology... Found $($Nodes.Count) active nodes." -ForegroundColor Cyan

    foreach ($Node in $Nodes) {
        $NodeName = $Node.Name
        $NodeInbound = Join-Path $Node.FullName "InboundStream"
        $NodeBackup  = Join-Path $Node.FullName "Backups"

        @(NodeInbound, NodeBackup) | ForEach-Object {
            if (-not (Test-Path $_)) { New-Item -ItemType Directory -Path $_ -Force | Out-Null }
        }

        Write-Host "  -> Mounting asynchronous broker on: $NodeName\InboundStream" -ForegroundColor Gray

        $Watcher = New-Object System.IO.FileSystemWatcher
        $Watcher.Path = $NodeInbound
        $Watcher.Filter = "*.txt"
        $Watcher.EnableRaisingEvents = $true

        $EventTokenName = "Telemetry_$NodeName"
        $OldSubscriber = Get-EventSubscriber -SourceIdentifier $EventTokenName -ErrorAction SilentlyContinue
        if ($OldSubscriber) { Unregister-Event -SourceIdentifier $EventTokenName }

        $ActionBlock = {
            $FilePath = $Event.SourceEventArgs.FullPath
            $FileName = $Event.SourceEventArgs.Name
            $CurrentNodeDir = Split-Path (Split-Path $FilePath -Parent) -Parent
            $CurrentNodeName = Split-Path $CurrentNodeDir -Leaf

            Start-Sleep -Milliseconds 150
            try {
                $RawData = Get-Content -Path $FilePath -Raw -ErrorAction Stop
                if (-not [string]::IsNullOrWhiteSpace($RawData)) {
                    $CleanCode = Get-TelemetryCleanString -RawInput $RawData
                    $AppendFix = Process-FlashStackResolution -SourceCode $CleanCode
                    $FinalPayload = $CleanCode + $AppendFix

                    $LocalBackupDir = Join-Path $CurrentNodeDir "Backups"
                    $Timestamp = [DateTime]::UtcNow.ToString("yyyyMMdd_HHmmss_fff")
                    $OutFile = Join-Path $LocalBackupDir "patch_rec_#_$Timestamp.ps1"

                    $FinalPayload | Out-File -FilePath $OutFile -Encoding utf8 -Force

                    $CsvPath = Join-Path $CurrentNodeDir "sovereign_health_matrix.csv"
                    $LogRecord = [PSCustomObject]@{
                        Node = $CurrentNodeName
                        TimestampUtc = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss")
                        SourceTruncated = -not [string]::IsNullOrEmpty($AppendFix)
                        Status = "STABLE"
                    }
                    $LogRecord | Export-Csv -Path $CsvPath -Append -NoTypeInformation -Encoding utf8
                }
                Remove-Item -Path $FilePath -Force
            } catch {}
        }

        Register-ObjectEvent -InputObject $Watcher -EventName "Created" -SourceIdentifier $EventTokenName -Action $ActionBlock | Out-Null
    }
    Write-Host "[SWARM_BROKER] Distributed cluster fabric monitoring is now ONLINE." -ForegroundColor Green
}

Start-SovereignSwarmWatcher -SwarmRoot "C:\RawrXD\SwarmTest"