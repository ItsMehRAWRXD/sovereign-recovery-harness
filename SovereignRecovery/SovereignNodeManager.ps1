# ==============================================================================
# SECTION 19: SOVEREIGN SWARM NODE PROVISIONER & LIFECYCLE MANAGER
# ==============================================================================
function New-SovereignNode {
    param(
        [Parameter(Mandatory=$true)]
        [string]$NodeName,
        [string]$BaseDir = "C:\RawrXD\SwarmTest"
    )

    $NodeRoot = Join-Path $BaseDir $NodeName
    $Inbound = Join-Path $NodeRoot "InboundStream"
    $Backups = Join-Path $NodeRoot "Backups"
    $Harness = Join-Path $NodeRoot "harness.ps1"

    foreach ($Folder in @($NodeRoot, $Inbound, $Backups)) {
        if (-not (Test-Path $Folder)) {
            New-Item -ItemType Directory -Path $Folder -Force | Out-Null
        }
    }

    $Body = @(
        'function Get-TelemetryCleanString { param($In) if ([string]::IsNullOrWhiteSpace($In)) { return "" }; return $In.Trim() }'
        'function Process-FlashStackResolution { param($Code) $S = [System.Collections.Generic.Stack[char]]::new(); foreach ($C in $Code.ToCharArray()) { if ($C -eq "{") { $S.Push("}") }; if ($C -eq "}" -and $S.Count -gt 0) { [void]$S.Pop() } }; return if ($S.Count -gt 0) { "`n" + ($S.ToArray() -join "") } else { "" } }'
        "`$Watcher = New-Object System.IO.FileSystemWatcher; `$Watcher.Path = `"$Inbound`"; `$Watcher.Filter = `"*.txt`"; `$Watcher.EnableRaisingEvents = `$true"
        "`$Action = { `$F = `$Event.SourceEventArgs.FullPath; Start-Sleep -Milliseconds 150; try { `$R = [System.IO.File]::ReadAllText(`$F); if (`$R) { `$C = Get-TelemetryCleanString `$R; `$X = Process-FlashStackResolution `$C; `$SName = `"patch_rec_#`" + (Get-Date -Format `"yyyyMMdd_HHmmss_fff`") + `".ps1`"; (`$C + `$X) | Out-File -FilePath (Join-Path `"$Backups`" `$SName) -Encoding utf8 -Force; `$Rec = [PSCustomObject]@{ Node = `"$NodeName`"; Status = `"STABLE`" }; `$Rec | Export-Csv -Path (Join-Path `"$NodeRoot`" `"sovereign_health_matrix.csv`") -Append -NoTypeInformation } } catch {} finally { Remove-Item -Path `$F -Force -ErrorAction SilentlyContinue } }"
        "Register-ObjectEvent -InputObject `$Watcher -EventName `"Created`" -SourceIdentifier `"Telemetry_$NodeName`" -Action `$Action | Out-Null"
        "while (`$true) { Start-Sleep -Seconds 1 }"
    ) -join "`r`n"

    $Body | Out-File -FilePath $Harness -Encoding utf8 -Force
    $Process = Start-Process -FilePath "pwsh" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$Harness`"" -WindowStyle Hidden -PassThru

    Write-Host "[NODE_PROVISIONER] $NodeName provisioned (PID: $($Process.Id), watching: $Inbound)" -ForegroundColor Green
    return $Process
}

function Stop-SovereignNode {
    param(
        [Parameter(Mandatory=$true)]
        [string]$NodeName,
        [string]$BaseDir = "C:\RawrXD\SwarmTest"
    )

    $NodeRoot = Join-Path $BaseDir $NodeName
    $Harness = Join-Path $NodeRoot "harness.ps1"

    Get-Process -Name pwsh, powershell -ErrorAction SilentlyContinue | Where-Object {
        $_.CommandLine -like "*$Harness*"
    } | Stop-Process -Force -ErrorAction SilentlyContinue

    $EventID = "Telemetry_$NodeName"
    if (Get-EventSubscriber -SourceIdentifier $EventID -ErrorAction SilentlyContinue) {
        Unregister-Event -SourceIdentifier $EventID -ErrorAction SilentlyContinue
    }

    Write-Host "[NODE_PROVISIONER] $NodeName stopped and unhooked." -ForegroundColor Yellow
}

function Restart-SovereignNode {
    param(
        [Parameter(Mandatory=$true)]
        [string]$NodeName,
        [string]$BaseDir = "C:\RawrXD\SwarmTest"
    )
    Stop-SovereignNode -NodeName $NodeName -BaseDir $BaseDir
    Start-Sleep -Milliseconds 500
    return (New-SovereignNode -NodeName $NodeName -BaseDir $BaseDir)
}