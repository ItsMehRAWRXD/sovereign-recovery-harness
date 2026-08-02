#Requires -Version 5.1
param(
    [string]$NodeId = ($env:COMPUTERNAME),
    [string]$SwarmRoot = "C:\RawrXD\SwarmTest",
    [string]$InboundStream = "InboundStream",
    [string]$BackupDir = "Backups",
    [string]$LogDir = "Logs",
    [int]$WatchIntervalMs = 500,
    [switch]$Daemon
)

$ErrorActionPreference = "Stop"
$NodeRoot = Join-Path $SwarmRoot $NodeId
$InboundPath = Join-Path $NodeRoot $InboundStream
$BackupPath = Join-Path $NodeRoot $BackupDir
$LogPath = Join-Path $NodeRoot $LogDir
$TelemetryLog = Join-Path $LogPath "telemetry.csv"

foreach ($d in @($NodeRoot, $InboundPath, $BackupPath, $LogPath)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

if (-not (Test-Path $TelemetryLog)) {
    "Timestamp,NodeId,FileName,Action,Success,LatencyMs,Error" | Out-File -FilePath $TelemetryLog -Encoding utf8
}

# Load SovereignEngine
$EnginePath = Join-Path (Split-Path $PSScriptRoot -Parent) "SovereignEngine.ps1"
if (Test-Path $EnginePath) { . $EnginePath }
else { throw "SovereignEngine.ps1 not found at $EnginePath" }

$Engine = [SovereignEngine]::new()

function Write-Telemetry {
    param([string]$FileName, [string]$Action, [bool]$Success, [double]$LatencyMs, [string]$ErrorMsg = "")
    $ts = (Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff")
    $errClean = $ErrorMsg -replace ',', ';' -replace "`r|`n", ' '
    "$ts,$NodeId,$FileName,$Action,$Success,$LatencyMs,$errClean" | Out-File -FilePath $TelemetryLog -Encoding utf8 -Append
}

function Backup-Payload {
    param([string]$SourceFile)
    $ts = Get-Date -Format "yyyyMMdd_HHmmss_fff"
    $base = [IO.Path]::GetFileNameWithoutExtension($SourceFile)
    $ext = [IO.Path]::GetExtension($SourceFile)
    $dest = Join-Path $BackupPath "patch_rec_${base}_${ts}${ext}"
    Copy-Item -Path $SourceFile -Destination $dest -Force
    return $dest
}

function Process-Payload {
    param([string]$FilePath)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $fileName = Split-Path $FilePath -Leaf
    try {
        $raw = Get-Content -Path $FilePath -Raw -Encoding utf8
        if ([string]::IsNullOrWhiteSpace($raw)) {
            Write-Telemetry -FileName $fileName -Action "SKIP_EMPTY" -Success $true -LatencyMs $sw.Elapsed.TotalMilliseconds
            Remove-Item -Path $FilePath -Force
            return
        }

        $backup = Backup-Payload -SourceFile $FilePath
        $result = $Engine.Execute($raw)

        if ($result.Success) {
            $outFile = Join-Path $NodeRoot "Outbox\$fileName"
            if (-not (Test-Path (Split-Path $outFile))) { New-Item -ItemType Directory -Path (Split-Path $outFile) -Force | Out-Null }
            $result.Output | Out-String | Out-File -FilePath $outFile -Encoding utf8
            Write-Telemetry -FileName $fileName -Action "EXEC_OK" -Success $true -LatencyMs $result.LatencyMs
        }
        else {
            $errFile = Join-Path $NodeRoot "Errors\$fileName.err"
            if (-not (Test-Path (Split-Path $errFile))) { New-Item -ItemType Directory -Path (Split-Path $errFile) -Force | Out-Null }
            $result.Error | Out-File -FilePath $errFile -Encoding utf8
            Write-Telemetry -FileName $fileName -Action "EXEC_FAIL" -Success $false -LatencyMs $result.LatencyMs -ErrorMsg $result.Error
        }

        Remove-Item -Path $FilePath -Force
    }
    catch {
        $sw.Stop()
        Write-Telemetry -FileName $fileName -Action "CRASH" -Success $false -LatencyMs $sw.Elapsed.TotalMilliseconds -ErrorMsg $_.Exception.Message
    }
}

function Start-FileSystemWatcher {
    $watcher = New-Object System.IO.FileSystemWatcher -ArgumentList $InboundPath, "*.ps1"
    $watcher.IncludeSubdirectories = $false
    $watcher.EnableRaisingEvents = $true

    $onCreated = Register-ObjectEvent -InputObject $watcher -EventName "Created" -Action {
        Start-Sleep -Milliseconds 100
        Process-Payload -FilePath $Event.SourceEventArgs.FullPath
    }

    $onRenamed = Register-ObjectEvent -InputObject $watcher -EventName "Renamed" -Action {
        if ($Event.SourceEventArgs.FullPath -like "*.ps1") {
            Start-Sleep -Milliseconds 100
            Process-Payload -FilePath $Event.SourceEventArgs.FullPath
        }
    }

    Write-Host "[NODE $NodeId] FileSystemWatcher active on $InboundPath" -ForegroundColor Green

    if ($Daemon) {
        while ($true) {
            Start-Sleep -Milliseconds $WatchIntervalMs
            Get-Event | Remove-Event -ErrorAction SilentlyContinue
        }
    }
    else {
        Write-Host "[NODE $NodeId] Polling mode. Press Ctrl+C to exit." -ForegroundColor Yellow
        while ($true) {
            Start-Sleep -Milliseconds $WatchIntervalMs
            $pending = Get-ChildItem -Path $InboundPath -Filter "*.ps1" -ErrorAction SilentlyContinue
            foreach ($f in $pending) { Process-Payload -FilePath $f.FullName }
        }
    }
}

# Drain any existing pending files on startup
$existing = Get-ChildItem -Path $InboundPath -Filter "*.ps1" -ErrorAction SilentlyContinue
foreach ($f in $existing) { Process-Payload -FilePath $f.FullName }

Start-FileSystemWatcher
