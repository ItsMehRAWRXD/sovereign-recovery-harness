# C:\RawrXD\SovereignRecovery\hardening\Set-SovereignLogRotation.ps1
# Purpose: Configures strict log rotation and size limits for all SovereignRecovery
#          event channels to prevent disk exhaustion during cascading alert states.
# Requires: Administrator elevation

param(
    [string]$LogName = 'SovereignRecovery/Operational',
    [string]$ApplicationLog = 'Application',
    [int]$MaxLogSizeMB = 1024,
    [int]$RetentionDays = 30,
    [string]$SiemDirectory = 'C:\\RawrXD\\SovereignRecovery\\siem',
    [string]$ReportsDirectory = 'C:\\RawrXD\\SovereignRecovery\\reports',
    [string]$BackupsDirectory = 'C:\\RawrXD\\SovereignRecovery\\Backups',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'

# ─── 1. Configure Custom Event Log ──────────────────────────────────
Write-Host "[LOGROTATE] Configuring custom event log: $LogName" -ForegroundColor Cyan
$LogPath = "HKLM:\\SYSTEM\\CurrentControlSet\\Services\\EventLog\\$LogName"
if (-not (Test-Path $LogPath)) {
    try {
        New-EventLog -LogName $LogName -Source 'SovereignRecovery' -ErrorAction Stop
        Write-Host "[LOGROTATE] Created custom log: $LogName" -ForegroundColor Green
    } catch {
        Write-Warning "[LOGROTATE] Could not create custom log (may require elevation): $($_.Exception.Message)"
    }
}

$MaxBytes = $MaxLogSizeMB * 1MB
if (Test-Path $LogPath) {
    Set-ItemProperty -Path $LogPath -Name 'MaxSize' -Value $MaxBytes -Force
    Set-ItemProperty -Path $LogPath -Name 'Retention' -Value 1 -Force  # 1 = Overwrite as needed
    Write-Host "[LOGROTATE] MaxSize set to $MaxLogSizeMB MB, Retention=Overwrite" -ForegroundColor Green
}

# ─── 2. Configure Application Log (SovereignRecovery source) ────────
$AppLogPath = "HKLM:\\SYSTEM\\CurrentControlSet\\Services\\EventLog\\$ApplicationLog"
if (Test-Path $AppLogPath) {
    $CurrentMax = (Get-ItemProperty -Path $AppLogPath -Name 'MaxSize' -ErrorAction SilentlyContinue).MaxSize
    if ($CurrentMax -lt $MaxBytes) {
        Set-ItemProperty -Path $AppLogPath -Name 'MaxSize' -Value $MaxBytes -Force
        Write-Host "[LOGROTATE] Application log MaxSize adjusted to $MaxLogSizeMB MB" -ForegroundColor Green
    }
}

# ─── 3. File-Based Log Rotation ─────────────────────────────────────
function Rotate-LogDirectory {
    param([string]$Directory, [string]$Pattern, [int]$MaxAgeDays)
    if (-not (Test-Path $Directory)) {
        Write-Warning "[LOGROTATE] Directory not found: $Directory"
        return
    }
    $Cutoff = [DateTime]::UtcNow.AddDays(-$MaxAgeDays)
    $Files = Get-ChildItem -Path $Directory -Filter $Pattern -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTimeUtc -lt $Cutoff }
    $Removed = 0
    $Reclaimed = 0
    foreach ($File in $Files) {
        try {
            $Size = $File.Length
            Remove-Item $File.FullName -Force -ErrorAction Stop
            $Removed++
            $Reclaimed += $Size
        } catch {
            Write-Warning "[LOGROTATE] Failed to remove $($File.Name): $($_.Exception.Message)"
        }
    }
    if ($Removed -gt 0) {
        Write-Host "[LOGROTATE] $Directory`: Removed $Removed files, reclaimed $([math]::Round($Reclaimed / 1MB, 2)) MB" -ForegroundColor Green
    }
}

function Compress-OldLogs {
    param([string]$Directory, [string]$Pattern, [int]$CompressAfterDays)
    if (-not (Test-Path $Directory)) { return }
    $Cutoff = [DateTime]::UtcNow.AddDays(-$CompressAfterDays)
    $Files = Get-ChildItem -Path $Directory -Filter $Pattern -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTimeUtc -lt $Cutoff -and $_.Extension -ne '.zip' }
    foreach ($File in $Files) {
        $ZipPath = Join-Path $Directory "$($File.BaseName).zip"
        try {
            Compress-Archive -Path $File.FullName -DestinationPath $ZipPath -Force -ErrorAction Stop
            Remove-Item $File.FullName -Force
            Write-Host "[LOGROTATE] Compressed $($File.Name) to $($File.BaseName).zip" -ForegroundColor Green
        } catch {
            Write-Warning "[LOGROTATE] Failed to compress $($File.Name): $($_.Exception.Message)"
        }
    }
}

if ($Apply) {
    Write-Host "`n[LOGROTATE] Applying rotation policies..." -ForegroundColor Cyan
    Rotate-LogDirectory -Directory $SiemDirectory -Pattern '*.json' -MaxAgeDays $RetentionDays
    Rotate-LogDirectory -Directory $SiemDirectory -Pattern '*.cef' -MaxAgeDays $RetentionDays
    Rotate-LogDirectory -Directory $SiemDirectory -Pattern '*.log' -MaxAgeDays $RetentionDays
    Rotate-LogDirectory -Directory $ReportsDirectory -Pattern '*.html' -MaxAgeDays $RetentionDays
    Rotate-LogDirectory -Directory $BackupsDirectory -Pattern '*.ps1' -MaxAgeDays $RetentionDays
    Rotate-LogDirectory -Directory $BackupsDirectory -Pattern '*.bak' -MaxAgeDays $RetentionDays

    Compress-OldLogs -Directory $SiemDirectory -Pattern '*.json' -CompressAfterDays 7
    Compress-OldLogs -Directory $ReportsDirectory -Pattern '*.html' -CompressAfterDays 7
} else {
    Write-Host "`n[LOGROTATE] DRY RUN — no files removed. Use -Apply to execute rotation." -ForegroundColor Yellow
    Write-Host "[LOGROTATE] Would rotate: $SiemDirectory, $ReportsDirectory, $BackupsDirectory" -ForegroundColor Yellow
}

# ─── 4. Disk Space Guard ────────────────────────────────────────────
$Disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" -ErrorAction SilentlyContinue
if ($Disk) {
    $FreePercent = [math]::Round(($Disk.FreeSpace / $Disk.Size) * 100, 2)
    Write-Host "`n[LOGROTATE] Current disk free space: $FreePercent% ($([math]::Round($Disk.FreeSpace / 1GB, 2)) GB)" -ForegroundColor Cyan
    if ($FreePercent -lt 10) {
        Write-Warning "[LOGROTATE] CRITICAL: Disk free space below 10%. Aggressive rotation recommended."
        if ($Apply) {
            Write-Host '[LOGROTATE] Executing emergency rotation (7-day retention)...' -ForegroundColor Red
            Rotate-LogDirectory -Directory $SiemDirectory -Pattern '*' -MaxAgeDays 7
            Rotate-LogDirectory -Directory $ReportsDirectory -Pattern '*' -MaxAgeDays 7
            Rotate-LogDirectory -Directory $BackupsDirectory -Pattern '*' -MaxAgeDays 7
        }
    } elseif ($FreePercent -lt 20) {
        Write-Warning "[LOGROTATE] WARNING: Disk free space below 20%. Consider reducing retention."
    }
}

# ─── 5. Scheduled Task Registration ───────────────────────────────────
if ($Apply) {
    $TaskName = 'SovereignRecovery-LogRotation'
    $Action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -File `"$PSCommandPath`" -Apply"
    $Trigger = New-ScheduledTaskTrigger -Daily -At '03:00'
    $Principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    try {
        $Existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($Existing) { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue }
        Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Principal $Principal -Settings $Settings -Force | Out-Null
        Write-Host "`n[LOGROTATE] Scheduled task registered: $TaskName (daily at 03:00)" -ForegroundColor Green
    } catch {
        Write-Warning "[LOGROTATE] Failed to register scheduled task: $($_.Exception.Message)"
    }
}

Write-Host "`n[LOGROTATE] Configuration complete." -ForegroundColor Cyan
