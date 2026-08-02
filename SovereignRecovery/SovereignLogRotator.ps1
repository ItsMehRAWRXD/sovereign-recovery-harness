#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Log Rotator - Automatic log archival and compression.
.DESCRIPTION
    Monitors log directories, rotates files exceeding size thresholds,
    compresses aged logs, and purges archives beyond retention.
#>
param(
    [string]$LogDir        = 'C:\RawrXD\SovereignRecovery\logs',
    [long]$MaxBytes        = 10MB,
    [int]$RetentionDays     = 7,
    [int]$PollMinutes      = 60
)

function Rotate-LogFile([string]$filePath) {
    $base = [System.IO.Path]::GetFileNameWithoutExtension($filePath)
    $ext  = [System.IO.Path]::GetExtension($filePath)
    $ts   = [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss')
    $arch = Join-Path $LogDir "${base}_${ts}${ext}"
    Move-Item $filePath $arch -Force
    Write-Host "[ROTATE] $filePath -> $arch"
    return $arch
}
function Compress-AgedLogs {
    $cutoff = [datetime]::UtcNow.AddDays(-1)
    Get-ChildItem $LogDir -File | Where-Object {
        $_.Extension -ne '.zip' -and $_.LastWriteTimeUtc -lt $cutoff
    } | ForEach-Object {
        $zip = $_.FullName + '.zip'
        Compress-Archive $_.FullName $zip -Force
        Remove-Item $_.FullName -Force
        Write-Host "[COMPRESS] $($_.Name) -> $zip"
    }
}
function Purge-OldArchives {
    $cutoff = [datetime]::UtcNow.AddDays(-$RetentionDays)
    Get-ChildItem $LogDir -Filter '*.zip' | Where-Object {
        $_.LastWriteTimeUtc -lt $cutoff
    } | ForEach-Object {
        Remove-Item $_.FullName -Force
        Write-Host "[PURGE] Removed old archive $($_.Name)"
    }
}
function Ensure-LogDir {
    if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
}

Ensure-LogDir
Write-Host "[ROTATOR] Monitoring $LogDir (max ${MaxBytes}B, ${RetentionDays}d retention)"
while ($true) {
    Ensure-LogDir
    Get-ChildItem $LogDir -File | Where-Object { $_.Length -gt $MaxBytes } | ForEach-Object {
        Rotate-LogFile $_.FullName
    }
    Compress-AgedLogs
    Purge-OldArchives
    Start-Sleep -Seconds ($PollMinutes * 60)
}
