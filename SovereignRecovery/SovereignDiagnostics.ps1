#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Diagnostics - Deep system analysis and troubleshooting.
.DESCRIPTION
    Collects process dumps, network state, disk usage, and
    framework logs into a single diagnostic bundle.
#>
param(
    [string]$OutputDir = 'C:\RawrXD\SovereignRecovery\diagnostics'
)

function Ensure-Dir {
    if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
}
function Collect-SystemInfo {
    $info = @{
        timestamp    = [datetime]::UtcNow.ToString('o')
        computerName = $env:COMPUTERNAME
        os           = $PSVersionTable.OS
        psVersion    = $PSVersionTable.PSVersion.ToString()
        clrVersion   = $PSVersionTable.ClrVersion.ToString()
    }
    return $info
}
function Collect-Processes {
    return Get-Process | Where-Object { $_.ProcessName -like '*Sovereign*' -or $_.ProcessName -like '*pwsh*' } | Select-Object Name,Id,CPU,WorkingSet,PagedMemorySize,StartTime
}
function Collect-Network {
    return Get-NetTCPConnection | Where-Object { $_.LocalPort -in 8080,8081,8082,8083,8090 } | Select-Object LocalAddress,LocalPort,RemoteAddress,RemotePort,State,OwningProcess
}
function Collect-DiskUsage {
    $dirs = @('C:\RawrXD\SovereignRecovery')
    return $dirs | ForEach-Object {
        $size = (Get-ChildItem $_ -Recurse -File | Measure-Object -Property Length -Sum).Sum
        @{ path=$_; sizeBytes=$size; sizeMB=[math]::Round($size/1MB,2) }
    }
}
function Collect-Logs {
    $logs = @()
    $logFiles = @('C:\RawrXD\SovereignRecovery\logs\SovereignRecovery.log','C:\RawrXD\SovereignRecovery\audit.jsonl','C:\RawrXD\SovereignRecovery\telemetry.jsonl')
    foreach ($lf in $logFiles) {
        if (Test-Path $lf) {
            $logs += @{ file=$lf; lines=(Get-Content $lf).Count; tail=((Get-Content $lf -Tail 20) -join "`n") }
        }
    }
    return $logs
}
function Build-DiagnosticBundle {
    Ensure-Dir
    $bundle = @{
        system    = Collect-SystemInfo
        processes = Collect-Processes
        network   = Collect-Network
        disk      = Collect-DiskUsage
        logs      = Collect-Logs
    }
    $ts = [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss')
    $outFile = Join-Path $OutputDir "diag_$ts.json"
    $bundle | ConvertTo-Json -Depth 5 | Set-Content $outFile -Encoding UTF8
    Write-Host "[DIAG] Bundle saved to $outFile"
    return $outFile
}
Build-DiagnosticBundle
