#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Version Control - Simple snapshot versioning for configs.
.DESCRIPTION
    Creates timestamped snapshots of tracked files, supports diff
    comparison, checkout, and automatic pruning of old versions.
#>
param(
    [string]$RepoDir     = 'C:\RawrXD\SovereignRecovery\versions',
    [string]$ManifestPath= 'C:\RawrXD\SovereignRecovery\version_manifest.json',
    [int]$KeepVersions   = 10
)

function Load-Manifest {
    if (Test-Path $ManifestPath) {
        try { return Get-Content $ManifestPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ versions=@(); tracked=@() } }
    }
    return @{ versions = @(); tracked = @() }
}
function Save-Manifest([hashtable]$m) {
    $m | ConvertTo-Json -Depth 5 | Set-Content $ManifestPath -Encoding UTF8
}
function Add-TrackedFile([string]$path) {
    $m = Load-Manifest
    if ($path -notin $m.tracked) {
        $m.tracked += $path
        Save-Manifest $m
        Write-Host "[VCS] Tracking $path"
    }
}
function New-Snapshot {
    $m = Load-Manifest
    $ts = [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss')
    $snapDir = Join-Path $RepoDir $ts
    New-Item -ItemType Directory -Path $snapDir -Force | Out-Null
    $files = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($f in $m.tracked) {
        if (Test-Path $f) {
            $name = [System.IO.Path]::GetFileName($f)
            Copy-Item $f (Join-Path $snapDir $name) -Force
            $sha = [System.Security.Cryptography.SHA256]::Create()
            $fs = [System.IO.FileStream]::new($f,'Open','Read')
            $hash = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLower()
            $fs.Close(); $sha.Dispose()
            $files.Add(@{ path=$f; hash=$hash; name=$name })
        }
    }
    $m.versions += @{ timestamp=$ts; files=$files }
    while ($m.versions.Count -gt $KeepVersions) {
        $old = $m.versions | Select-Object -First 1
        $oldDir = Join-Path $RepoDir $old.timestamp
        if (Test-Path $oldDir) { Remove-Item $oldDir -Recurse -Force }
        $m.versions = $m.versions | Select-Object -Skip 1
    }
    Save-Manifest $m
    Write-Host "[VCS] Snapshot $ts created with $($files.Count) files"
}
function Get-Diff([string]$v1,[string]$v2) {
    $m = Load-Manifest
    $a = $m.versions | Where-Object { $_.timestamp -eq $v1 }
    $b = $m.versions | Where-Object { $_.timestamp -eq $v2 }
    if (-not $a -or -not $b) { throw "Version not found" }
    $diffs = @()
    foreach ($f in $a.files) {
        $match = $b.files | Where-Object { $_.path -eq $f.path }
        if (-not $match) { $diffs += "- REMOVED: $($f.path)" }
        elseif ($match.hash -ne $f.hash) { $diffs += "* CHANGED: $($f.path)" }
    }
    foreach ($f in $b.files) {
        $match = $a.files | Where-Object { $_.path -eq $f.path }
        if (-not $match) { $diffs += "+ ADDED: $($f.path)" }
    }
    return $diffs
}
function Restore-Version([string]$timestamp) {
    $m = Load-Manifest
    $v = $m.versions | Where-Object { $_.timestamp -eq $timestamp }
    if (-not $v) { throw "Version $timestamp not found" }
    $snapDir = Join-Path $RepoDir $timestamp
    foreach ($f in $v.files) {
        $src = Join-Path $snapDir $f.name
        if (Test-Path $src) {
            Copy-Item $src $f.path -Force
            Write-Host "[VCS] Restored $($f.path)"
        }
    }
}

Export-ModuleMember -Function Add-TrackedFile,New-Snapshot,Get-Diff,Restore-Version
