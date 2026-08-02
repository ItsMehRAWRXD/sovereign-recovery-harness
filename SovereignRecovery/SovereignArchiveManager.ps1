#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Archive Manager - Long-term cold storage with indexing.
.DESCRIPTION
    Compresses and moves aged files to archive storage,
    maintains a searchable index, and supports retrieval requests.
#>
param(
    [string]$SourceDir   = 'C:\RawrXD\SovereignRecovery\logs',
    [string]$ArchiveDir  = 'C:\RawrXD\SovereignRecovery\archive',
    [string]$IndexPath   = 'C:\RawrXD\SovereignRecovery\archive_index.json',
    [int]$AgeDays        = 7
)

function Ensure-Dirs {
    foreach ($d in $ArchiveDir,(Split-Path $IndexPath)) {
        if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    }
}
function Load-Index {
    if (Test-Path $IndexPath) {
        try { return Get-Content $IndexPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ entries=@() } }
    }
    return @{ entries = @() }
}
function Save-Index([hashtable]$idx) {
    $idx | ConvertTo-Json -Depth 5 | Set-Content $IndexPath -Encoding UTF8
}
function Archive-File([System.IO.FileInfo]$file) {
    $ts = [datetime]::UtcNow.ToString('yyyyMMdd_HHmmss')
    $zipName = "{0}_{1}.zip" -f $file.BaseName,$ts
    $zipPath = Join-Path $ArchiveDir $zipName
    Compress-Archive $file.FullName $zipPath -Force
    Remove-Item $file.FullName -Force
    $entry = @{
        originalName = $file.Name
        originalPath = $file.FullName
        archivePath  = $zipPath
        archivedAt   = [datetime]::UtcNow.ToString('o')
        size         = $file.Length
    }
    return $entry
}
function Run-Archival {
    Ensure-Dirs
    $index = Load-Index
    $cutoff = [datetime]::UtcNow.AddDays(-$AgeDays)
    Get-ChildItem $SourceDir -File | Where-Object { $_.LastWriteTime -lt $cutoff } | ForEach-Object {
        $entry = Archive-File $_
        $index.entries += $entry
        Write-Host "[ARCHIVE] $($_.Name) -> $($entry.archivePath)"
    }
    Save-Index $index
    Write-Host "[ARCHIVE] Indexed $($index.entries.Count) total archives"
}
function Search-Archive([string]$pattern) {
    $index = Load-Index
    return $index.entries | Where-Object { $_.originalName -like $pattern }
}
function Retrieve-Archive([string]$archivePath,[string]$destination) {
    if (-not (Test-Path $archivePath)) { throw "Archive not found: $archivePath" }
    Expand-Archive $archivePath $destination -Force
    Write-Host "[ARCHIVE] Retrieved $archivePath to $destination"
}

Export-ModuleMember -Function Run-Archival,Search-Archive,Retrieve-Archive
