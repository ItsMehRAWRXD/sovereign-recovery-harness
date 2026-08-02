#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Backup Engine - Incremental file backup with deduplication.
.DESCRIPTION
    Scans source directories, computes SHA-256 hashes, and copies
    only changed files to a versioned backup tree.
#>
param(
    [string[]]$SourceDirs = @('C:\RawrXD\SovereignRecovery'),
    [string]$BackupRoot   = 'C:\RawrXD\SovereignRecovery\backups',
    [string]$ManifestPath = 'C:\RawrXD\SovereignRecovery\backup_manifest.json'
)

function Load-Manifest {
    if (Test-Path $ManifestPath) {
        try { return Get-Content $ManifestPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ versions=@() } }
    }
    return @{ versions = @() }
}
function Save-Manifest([hashtable]$m) {
    $m | ConvertTo-Json -Depth 5 | Set-Content $ManifestPath -Encoding UTF8
}
function Get-FileHashQuick([string]$path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.FileStream]::new($path,'Open','Read')
    $hash = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLower()
    $fs.Close(); $sha.Dispose()
    return $hash
}
function Run-Backup {
    $ts = [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss')
    $dest = Join-Path $BackupRoot $ts
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    $manifest = Load-Manifest
    $lastVersion = ($manifest.versions | Select-Object -Last 1)
    $lastHashes = @{}
    if ($lastVersion) {
        foreach ($f in $lastVersion.files) { $lastHashes[$f.path] = $f.hash }
    }
    $files = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($src in $SourceDirs) {
        Get-ChildItem $src -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($src.Length).TrimStart('\')
            $hash = Get-FileHashQuick $_.FullName
            $outPath = Join-Path $dest $rel
            $outDir = Split-Path $outPath
            if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
            if ($lastHashes[$_.FullName] -ne $hash) {
                Copy-Item $_.FullName $outPath -Force
                Write-Host "[BACKUP] Copied $rel"
            } else {
                $prev = Join-Path (Join-Path $BackupRoot $lastVersion.timestamp) $rel
                if (Test-Path $prev) {
                    Copy-Item $prev $outPath -Force
                    Write-Host "[BACKUP] Linked $rel"
                } else {
                    Copy-Item $_.FullName $outPath -Force
                }
            }
            $files.Add(@{ path=$_.FullName; hash=$hash; size=$_.Length; rel=$rel })
        }
    }
    $manifest.versions += @{
        timestamp = $ts
        fileCount = $files.Count
        files     = $files
    }
    Save-Manifest $manifest
    Write-Host "[BACKUP] Completed version $ts with $($files.Count) files"
}
Run-Backup
