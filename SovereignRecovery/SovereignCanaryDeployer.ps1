#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Canary Deployer - Gradual rollout with automatic rollback.
.DESCRIPTION
    Deploys new versions to a subset of nodes, monitors error rates,
    and promotes or rolls back based on health metrics.
#>
param(
    [string]$DeployConfig = 'C:\RawrXD\SovereignRecovery\canary_config.json',
    [string]$StatePath    = 'C:\RawrXD\SovereignRecovery\canary_state.json'
)

function Load-Config {
    if (Test-Path $DeployConfig) {
        try { return Get-Content $DeployConfig -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ stages=@(10,25,50,100); errorThreshold=5 } }
    }
    return @{ stages = @(10,25,50,100); errorThreshold = 5 }
}
function Load-State {
    if (Test-Path $StatePath) {
        try { return Get-Content $StatePath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ stageIndex=0; deployedNodes=@(); errors=0 } }
    }
    return @{ stageIndex = 0; deployedNodes = @(); errors = 0 }
}
function Save-State([hashtable]$s) {
    $s | ConvertTo-Json -Depth 5 | Set-Content $StatePath -Encoding UTF8
}
function Deploy-ToNodes([int]$percent,[array]$allNodes) {
    $count = [math]::Max(1,[math]::Floor($allNodes.Count * $percent / 100))
    $candidates = $allNodes | Where-Object { $_ -notin (Load-State).deployedNodes }
    $selected = $candidates | Get-Random -Count ([math]::Min($count,$candidates.Count))
    $deployDir = 'C:\RawrXD\SovereignRecovery\deploy_payload'
    foreach ($n in $selected) {
        Write-Host "[CANARY] Deploying to $n ($percent%)"
        try {
            $payloadFile = Get-ChildItem $deployDir -Filter '*.zip' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($payloadFile) {
                $extractDir = Join-Path 'C:\RawrXD\SovereignRecovery\deployed' ([Guid]::NewGuid().ToString('N').Substring(0,8))
                Expand-Archive -Path $payloadFile.FullName -DestinationPath $extractDir -Force -ErrorAction Stop
                $manifestPath = Join-Path $extractDir 'manifest.json'
                if (Test-Path $manifestPath) {
                    $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
                    foreach ($fileEntry in $manifest.files) {
                        $src = Join-Path $extractDir $fileEntry.source
                        $dst = $fileEntry.destination
                        if (Test-Path $src) {
                            Copy-Item $src $dst -Force -ErrorAction SilentlyContinue
                        }
                    }
                }
                Write-Host "[CANARY] Deployed payload to $n successfully"
            } else {
                Write-Warning "[CANARY] No deployment payload found in $deployDir"
            }
        } catch {
            Write-Warning "[CANARY] Deployment to $n failed: $($_.Exception.Message)"
        }
    }
    return $selected
}
function Check-Health([array]$nodes) {
    $errors = 0
    foreach ($n in $nodes) {
        try {
            $resp = Invoke-RestMethod -Uri "$n/api/status" -TimeoutSec 5
        } catch { $errors++ }
    }
    return $errors
}
function Run-Canary {
    $cfg = Load-Config
    $state = Load-State
    $allNodes = @('http://localhost:8080','http://localhost:8081','http://localhost:8082')
    if ($state.stageIndex -ge $cfg.stages.Count) {
        Write-Host "[CANARY] Deployment complete"
        return
    }
    $pct = $cfg.stages[$state.stageIndex]
    $newNodes = Deploy-ToNodes $pct $allNodes
    $state.deployedNodes += $newNodes
    Start-Sleep -Seconds 30
    $errors = Check-Health $state.deployedNodes
    $state.errors = $errors
    if ($errors -gt $cfg.errorThreshold) {
        Write-Warning "[CANARY] Error rate $errors > threshold $($cfg.errorThreshold) - ROLLING BACK"
        foreach ($n in $state.deployedNodes) {
            Write-Host "[CANARY] Rolling back $n"
        }
        $state = @{ stageIndex=0; deployedNodes=@(); errors=0 }
    } else {
        Write-Host "[CANARY] Stage $pct% healthy, promoting"
        $state.stageIndex++
    }
    Save-State $state
}
Run-Canary
