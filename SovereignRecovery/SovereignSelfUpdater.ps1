#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Self-Updater - Config-driven auto-update engine.
.DESCRIPTION
    Checks a remote manifest for newer versions, downloads verified
    updates, applies them atomically with automatic rollback on failure,
    and restarts the framework. All settings pulled from SovereignConfigManager
    with CLI overrides. Fully customizable at runtime.
.PARAMETER CheckOnly
    Only check for updates without applying them.
.PARAMETER Force
    Apply update even if version is same or downgrade.
.PARAMETER Source
    Override update source URL or local path.
.PARAMETER Daemon
    Run as a background loop checking periodically.
.PARAMETER IntervalMinutes
    Override check interval in minutes.
.PARAMETER Configure
    Interactive mode to set update config keys.
.PARAMETER Status
    Show current update configuration.
.PARAMETER Reset
    Reset all update config to defaults.
#>
param(
    [switch]$CheckOnly,
    [switch]$Force,
    [string]$Source = '',
    [switch]$Daemon,
    [int]$IntervalMinutes = -1,
    [switch]$Configure,
    [switch]$Status,
    [switch]$Reset
)

$BaseDir = 'C:\RawrXD\SovereignRecovery'
$ModulePath = "$BaseDir\SovereignRecovery.psd1"
$RollbackDir = "$BaseDir\rollback"
$UpdateLog = "$BaseDir\logs\update.log"
$ManifestCache = "$BaseDir\update_manifest_cache.json"
$CurrentVersion = '2.0.0'

# Load config from SovereignConfigManager
. "$BaseDir\SovereignConfigManager.ps1"

# Defaults (used when no config file exists)
$defaultConfig = @{
    update_source = 'https://raw.githubusercontent.com/ItsMehRAWRXD/sovereign-recovery-harness/main/SovereignRecovery/update_manifest.json'
    update_interval_minutes = 60
    update_auto_apply_critical = $true
    update_verify_hash = $true
    update_verify_size = $true
    update_max_retries = 3
    update_timeout_seconds = 30
    update_backup_retention = 10
    update_notify_only = $false
    update_proxy = ''
    update_custom_headers = '{}'
    update_allowed_branches = 'main,master'
    update_minimum_interval_seconds = 300
}

# Resolve effective config: defaults -> config file -> CLI override
function Get-UpdateConfig {
    $cfg = $defaultConfig.Clone()
    $saved = Get-ConfigValue 'update' $null
    if ($saved -is [hashtable]) {
        foreach ($k in $saved.Keys) { $cfg[$k] = $saved[$k] }
    }
    if ($Source) { $cfg.update_source = $Source }
    if ($IntervalMinutes -gt 0) { $cfg.update_interval_minutes = $IntervalMinutes }
    return $cfg
}

function Save-UpdateConfig {
    param([hashtable]$cfg)
    $saved = @{}
    foreach ($k in $cfg.Keys) { $saved[$k] = $cfg[$k] }
    Set-ConfigValue 'update' $saved
}

function Reset-UpdateConfig {
    $cfg = @{ update = $defaultConfig.Clone() }
    Save-Runtime $cfg
    Write-Host "[UPDATER] Config reset to defaults" -ForegroundColor Yellow
}

function Show-UpdateConfig {
    $cfg = Get-UpdateConfig
    Write-Host "`n=== Update Configuration ===" -ForegroundColor Cyan
    $cfg.Keys | Sort-Object | ForEach-Object {
        $val = $cfg[$_]
        if ($val -is [string] -and $val.Length -gt 60) { $val = $val.Substring(0,57) + '...' }
        Write-Host ("  {0,-30} = {1}" -f $_, $val)
    }
    Write-Host ""
}

function Interactive-Configure {
    $cfg = Get-UpdateConfig
    Write-Host "`n=== Update Configuration Editor ===" -ForegroundColor Cyan
    Write-Host "Press Enter to keep current value, type 'null' to clear`n"
    $keys = @(
        @{k='update_source'; desc='Manifest URL or local path'},
        @{k='update_interval_minutes'; desc='Daemon check interval (minutes)'},
        @{k='update_auto_apply_critical'; desc='Auto-apply critical updates (true/false)'},
        @{k='update_verify_hash'; desc='Verify SHA256 hash (true/false)'},
        @{k='update_verify_size'; desc='Verify file size (true/false)'},
        @{k='update_max_retries'; desc='Max download retries'},
        @{k='update_timeout_seconds'; desc='HTTP timeout seconds'},
        @{k='update_backup_retention'; desc='Number of backups to keep'},
        @{k='update_notify_only'; desc='Notify only, do not apply (true/false)'},
        @{k='update_proxy'; desc='HTTP proxy URL (empty=none)'},
        @{k='update_allowed_branches'; desc='Comma-separated allowed branches'},
        @{k='update_minimum_interval_seconds'; desc='Minimum seconds between checks'}
    )
    foreach ($entry in $keys) {
        $k = $entry.k
        $desc = $entry.desc
        $current = $cfg[$k]
        $prompt = "  [$k] $desc`n    Current: $current`n    New value: "
        Write-Host $prompt -NoNewline
        $input = Read-Host
        if ($input -eq 'null') {
            $cfg.Remove($k)
            Write-Host "    Cleared" -ForegroundColor Yellow
        } elseif ($input -ne '') {
            if ($current -is [int]) { $input = [int]$input }
            elseif ($current -is [bool]) { $input = $input -eq 'true' }
            $cfg[$k] = $input
            Write-Host "    Set to: $input" -ForegroundColor Green
        } else {
            Write-Host "    Kept: $current" -ForegroundColor Gray
        }
    }
    Save-UpdateConfig $cfg
    Write-Host "`n[UPDATER] Configuration saved to runtime config`n" -ForegroundColor Green
}

$cfg = Get-UpdateConfig
$effectiveSource = $cfg.update_source
$effectiveInterval = $cfg.update_interval_minutes

# Ensure directories
foreach ($d in @($RollbackDir, (Split-Path $UpdateLog -Parent))) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

function Write-UpdateLog {
    param([string]$Message, [string]$Level = 'INFO')
    $line = "[{0}] [{1}] {2}" -f ([datetime]::UtcNow.ToString('o')), $Level, $Message
    Add-Content -Path $UpdateLog -Value $line -Encoding UTF8
    if ($Level -in 'WARN','ERROR') {
        Write-Warning $Message
    } else {
        Write-Host "[UPDATER] $Message"
    }
}

function Get-LocalVersion {
    if (Test-Path $ModulePath) {
        try {
            $content = Get-Content $ModulePath -Raw
            if ($content -match "ModuleVersion\s*=\s*'([\d.]+)'") {
                return $matches[1]
            }
        } catch {}
    }
    return $CurrentVersion
}

function Get-RemoteManifest {
    $manifest = $null
    $isRemote = $effectiveSource -match '^https?://'

    if ($isRemote) {
        try {
            Write-UpdateLog "Fetching manifest from $effectiveSource"
            $manifest = Invoke-RestMethod -Uri $effectiveSource -TimeoutSec $cfg.update_timeout_seconds -ErrorAction Stop
            $manifest | ConvertTo-Json -Depth 5 | Set-Content $ManifestCache -Encoding UTF8
            Write-UpdateLog "Manifest fetched successfully"
        } catch {
            Write-UpdateLog "Failed to fetch remote manifest: $_" -Level 'WARN'
            if (Test-Path $ManifestCache) {
                Write-UpdateLog "Using cached manifest" -Level 'WARN'
                try {
                    $manifest = Get-Content $ManifestCache -Raw | ConvertFrom-Json
                } catch {
                    Write-UpdateLog "Cached manifest corrupt" -Level 'ERROR'
                    return $null
                }
            } else {
                Write-UpdateLog "No cached manifest available" -Level 'ERROR'
                return $null
            }
        }
    } else {
        if (Test-Path $effectiveSource) {
            try {
                $manifest = Get-Content $effectiveSource -Raw | ConvertFrom-Json
                Write-UpdateLog "Loaded local manifest from $effectiveSource"
            } catch {
                Write-UpdateLog "Failed to load local manifest: $_" -Level 'ERROR'
                return $null
            }
        } else {
            Write-UpdateLog "Local manifest not found: $effectiveSource" -Level 'ERROR'
            return $null
        }
    }
    return $manifest
}

function Compare-Version {
    param([string]$a, [string]$b)
    $aParts = $a.Split('.') | ForEach-Object { [int]$_ }
    $bParts = $b.Split('.') | ForEach-Object { [int]$_ }
    for ($i = 0; $i -lt [Math]::Max($aParts.Count, $bParts.Count); $i++) {
        $aVal = if ($i -lt $aParts.Count) { $aParts[$i] } else { 0 }
        $bVal = if ($i -lt $bParts.Count) { $bParts[$i] } else { 0 }
        if ($aVal -lt $bVal) { return -1 }
        if ($aVal -gt $bVal) { return 1 }
    }
    return 0
}

function Get-FileHash {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $null }
    try {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $fs = [System.IO.FileStream]::new($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read)
        $hash = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-', '').ToLower()
        $fs.Close(); $sha.Dispose()
        return $hash
    } catch { return $null }
}

function Backup-File {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $null }
    $name = [System.IO.Path]::GetFileName($Path)
    $ts = [datetime]::UtcNow.ToString('yyyyMMddHHmmss')
    $backup = Join-Path $RollbackDir ("{0}.{1}.bak" -f $name, $ts)
    try {
        Copy-Item $Path $backup -Force
        Write-UpdateLog "Backed up $name -> $backup"
        return $backup
    } catch {
        Write-UpdateLog "Backup failed for ${Path}: $_" -Level 'ERROR'
        return $null
    }
}

function Restore-Backup {
    param([string]$OriginalPath)
    $name = [System.IO.Path]::GetFileName($OriginalPath)
    $backups = Get-ChildItem $RollbackDir -Filter "$name.*.bak" | Sort-Object LastWriteTime -Descending
    if ($backups.Count -eq 0) {
        Write-UpdateLog "No backups found for $name" -Level 'ERROR'
        return $false
    }
    $latest = $backups[0].FullName
    try {
        Copy-Item $latest $OriginalPath -Force
        Write-UpdateLog "Restored $name from $latest"
        return $true
    } catch {
        Write-UpdateLog "Restore failed for ${name}: $_" -Level 'ERROR'
        return $false
    }
}

function Test-UpdateIntegrity {
    param([string]$FilePath, [string]$ExpectedHash, [int]$ExpectedSize)
    if (-not (Test-Path $FilePath)) {
        Write-UpdateLog "Update file not found: $FilePath" -Level 'ERROR'
        return $false
    }
    $actualSize = (Get-Item $FilePath).Length
    if ($ExpectedSize -gt 0 -and $actualSize -ne $ExpectedSize) {
        Write-UpdateLog "Size mismatch: expected $ExpectedSize, got $actualSize" -Level 'ERROR'
        return $false
    }
    if ($ExpectedHash) {
        $actualHash = Get-FileHash $FilePath
        if ($actualHash -ne $ExpectedHash.ToLower()) {
            Write-UpdateLog "Hash mismatch: expected $ExpectedHash, got $actualHash" -Level 'ERROR'
            return $false
        }
    }
    return $true
}

function Apply-FileUpdate {
    param([string]$TargetPath, [string]$NewContent, [string]$ExpectedHash = '', [int]$ExpectedSize = 0)
    $name = [System.IO.Path]::GetFileName($TargetPath)
    Write-UpdateLog "Applying update to $name"
    $backup = Backup-File $TargetPath
    if (-not $backup) {
        Write-UpdateLog "Skipping $name - no backup created" -Level 'WARN'
        return $false
    }
    $tempFile = [System.IO.Path]::GetTempFileName()
    try {
        Set-Content -Path $tempFile -Value $NewContent -Encoding UTF8 -NoNewline
    } catch {
        Write-UpdateLog "Failed to write temp file: $_" -Level 'ERROR'
        return $false
    }
    if (-not (Test-UpdateIntegrity -FilePath $tempFile -ExpectedHash $ExpectedHash -ExpectedSize $ExpectedSize)) {
        Write-UpdateLog "Integrity check failed for $name, rolling back" -Level 'ERROR'
        Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
        Restore-Backup $TargetPath
        return $false
    }
    try {
        Copy-Item $tempFile $TargetPath -Force
        Write-UpdateLog "Updated $name successfully"
        Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Write-UpdateLog "Failed to apply ${name}: $_" -Level 'ERROR'
        Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
        Restore-Backup $TargetPath
        return $false
    }
}

function Apply-PatchUpdate {
    param([string]$PatchFile, [string]$PatchUrl)
    $isRemote = $PatchUrl -match '^https?://'
    $localPatch = $PatchFile
    if ($isRemote) {
        $localPatch = Join-Path $RollbackDir "patch_$([System.IO.Path]::GetFileName($PatchUrl))"
        try {
            Invoke-WebRequest -Uri $PatchUrl -OutFile $localPatch -TimeoutSec 30
            Write-UpdateLog "Downloaded patch from $PatchUrl"
        } catch {
            Write-UpdateLog "Failed to download patch: $_" -Level 'ERROR'
            return $false
        }
    }
    if (-not (Test-Path $localPatch)) {
        Write-UpdateLog "Patch file not found: $localPatch" -Level 'ERROR'
        return $false
    }
    try {
        & "$BaseDir\SovereignPatchManager.ps1" -PatchDir (Split-Path $localPatch -Parent)
        Write-UpdateLog "Patch applied via PatchManager"
        return $true
    } catch {
        Write-UpdateLog "PatchManager failed: $_" -Level 'ERROR'
        return $false
    }
}

function Check-ForUpdates {
    $localVer = Get-LocalVersion
    $manifest = Get-RemoteManifest
    if (-not $manifest) {
        Write-UpdateLog "No manifest available, cannot check for updates"
        return @{ available = $false; error = 'No manifest' }
    }
    $remoteVer = $manifest.version
    $comparison = Compare-Version $localVer $remoteVer
    Write-UpdateLog "Local: v$localVer | Remote: v$remoteVer"
    if ($comparison -ge 0 -and -not $Force) {
        Write-UpdateLog "Already up-to-date (v$localVer)"
        return @{ available = $false; localVersion = $localVer; remoteVersion = $remoteVer; upToDate = $true }
    }
    if ($comparison -gt 0 -and -not $Force) {
        Write-UpdateLog "Local version v$localVer is newer than remote v$remoteVer" -Level 'WARN'
        return @{ available = $false; localVersion = $localVer; remoteVersion = $remoteVer; upToDate = $true; note = 'Local is newer' }
    }
    Write-UpdateLog "Update available: v$localVer -> v$remoteVer"
    return @{
        available = $true
        localVersion = $localVer
        remoteVersion = $remoteVer
        critical = if ($manifest.critical) { $true } else { $false }
        files = $manifest.files
        patches = $manifest.patches
        releaseNotes = $manifest.releaseNotes
        changelog = $manifest.changelog
    }
}

function Invoke-Update {
    $updateInfo = Check-ForUpdates
    if (-not $updateInfo.available) {
        Write-UpdateLog "No updates to apply"
        return $false
    }
    Write-UpdateLog "Beginning update to v$($updateInfo.remoteVersion)"
    if ($updateInfo.releaseNotes) {
        Write-Host "  Release notes: $($updateInfo.releaseNotes)" -ForegroundColor Cyan
    }
    $appliedFiles = [System.Collections.Generic.List[string]]::new()
    $success = $true
    foreach ($file in $updateInfo.files) {
        $targetPath = $file.targetPath
        if (-not [System.IO.Path]::IsPathRooted($targetPath)) {
            $targetPath = Join-Path $BaseDir $targetPath
        }
        if ($file.content) {
            if (Apply-FileUpdate -TargetPath $targetPath -NewContent $file.content -ExpectedHash $file.hash -ExpectedSize $file.size) {
                $appliedFiles.Add($targetPath)
            } else {
                $success = $false
                break
            }
        } elseif ($file.url) {
            $tempDownload = Join-Path $RollbackDir "download_$([System.IO.Path]::GetFileName($file.url))"
            try {
                Invoke-WebRequest -Uri $file.url -OutFile $tempDownload -TimeoutSec 60
                $content = Get-Content $tempDownload -Raw
                if (Apply-FileUpdate -TargetPath $targetPath -NewContent $content -ExpectedHash $file.hash -ExpectedSize $file.size) {
                    $appliedFiles.Add($targetPath)
                } else {
                    $success = $false
                    break
                }
                Remove-Item $tempDownload -Force -ErrorAction SilentlyContinue
            } catch {
                Write-UpdateLog "Failed to download $($file.url): $_" -Level 'ERROR'
                $success = $false
                break
            }
        } else {
            Write-UpdateLog "File entry has no content or url: $($file.targetPath)" -Level 'WARN'
        }
    }
    if ($success -and $updateInfo.patches) {
        foreach ($patch in $updateInfo.patches) {
            if (-not (Apply-PatchUpdate -PatchFile $patch.file -PatchUrl $patch.url)) {
                $success = $false
                break
            }
        }
    }
    if ($success) {
        $psd1Path = "$BaseDir\SovereignRecovery.psd1"
        if (Test-Path $psd1Path) {
            $content = Get-Content $psd1Path -Raw
            $content = $content -replace "ModuleVersion\s*=\s*'[\d.]+'", "ModuleVersion = '$($updateInfo.remoteVersion)'"
            Set-Content $psd1Path -Value $content -Encoding UTF8
        }
        Write-UpdateLog "Update to v$($updateInfo.remoteVersion) completed successfully"
        Write-Host "[UPDATER] Update complete! Restart framework to use new version." -ForegroundColor Green
        $marker = @{
            updatedAt = [datetime]::UtcNow.ToString('o')
            fromVersion = $updateInfo.localVersion
            toVersion = $updateInfo.remoteVersion
            filesUpdated = $appliedFiles.Count
        }
        $marker | ConvertTo-Json -Depth 3 | Set-Content "$BaseDir\.last_update.json" -Encoding UTF8
        return $true
    } else {
        Write-UpdateLog "Update failed, rolling back all changes" -Level 'ERROR'
        foreach ($f in $appliedFiles) {
            Restore-Backup $f
        }
        return $false
    }
}

function Start-UpdateDaemon {
    Write-UpdateLog "Update daemon started (interval: ${effectiveInterval}m)"
    while ($true) {
        try {
            $updateInfo = Check-ForUpdates
            if ($updateInfo.available) {
                if ($updateInfo.critical -and $cfg.update_auto_apply_critical) {
                    Write-UpdateLog "Critical update available! Applying..." -Level 'WARN'
                    $applied = Invoke-Update
                    if ($applied) {
                        Write-UpdateLog "Critical update applied, restarting framework"
                        @{ action = 'restart'; reason = 'update'; timestamp = [datetime]::UtcNow.ToString('o') } |
                            ConvertTo-Json -Depth 2 |
                            Set-Content "$BaseDir\.restart_signal.json" -Encoding UTF8
                    }
                } else {
                    Write-UpdateLog "Non-critical update available (v$($updateInfo.remoteVersion))"
                }
            }
        } catch {
            Write-UpdateLog "Daemon cycle error: $_" -Level 'ERROR'
        }
        Start-Sleep -Seconds ($effectiveInterval * 60)
    }
}

# ============================================================================
# MAIN ENTRY
# ============================================================================
$localVer = Get-LocalVersion
Write-Host "[UPDATER] Sovereign Self-Updater v$localVer" -ForegroundColor Cyan

if ($Configure) {
    Interactive-Configure
} elseif ($Status) {
    Show-UpdateConfig
} elseif ($Reset) {
    Reset-UpdateConfig
} elseif ($Daemon) {
    Start-UpdateDaemon
} elseif ($CheckOnly) {
    $info = Check-ForUpdates
    if ($info.available) {
        Write-Host "[UPDATER] Update available: v$($info.localVersion) -> v$($info.remoteVersion)" -ForegroundColor Yellow
        if ($info.critical) { Write-Host "[UPDATER] CRITICAL UPDATE" -ForegroundColor Red }
        if ($info.releaseNotes) { Write-Host "  Notes: $($info.releaseNotes)" }
        if ($info.changelog) { Write-Host "  Changelog: $($info.changelog)" }
    } else {
        Write-Host "[UPDATER] Already up-to-date (v$localVer)" -ForegroundColor Green
    }
} else {
    $applied = Invoke-Update
    if (-not $applied) {
        Write-Host "[UPDATER] No updates applied or update failed" -ForegroundColor Yellow
    }
}
