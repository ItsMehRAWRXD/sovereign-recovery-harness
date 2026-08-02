#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Replication Engine - File synchronization across nodes.
.DESCRIPTION
    Compares file hashes between source and replica directories,
    pushes deltas, and resolves conflicts by timestamp or hash.
#>
param(
    [string]$SourceDir   = 'C:\RawrXD\SovereignRecovery',
    [string]$ReplicaDir  = 'C:\RawrXD\SovereignRecovery\replica',
    [string]$StateFile   = 'C:\RawrXD\SovereignRecovery\replication_state.json',
    [int]$PollSeconds    = 60
)

function Load-State {
    if (Test-Path $StateFile) {
        try { return Get-Content $StateFile -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ files=@{} } }
    }
    return @{ files = @{} }
}
function Save-State([hashtable]$s) {
    $s | ConvertTo-Json -Depth 5 | Set-Content $StateFile -Encoding UTF8
}
function Get-FileHashQuick([string]$path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.FileStream]::new($path,'Open','Read')
    $hash = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-','').ToLower()
    $fs.Close(); $sha.Dispose()
    return $hash
}
function Sync-Directory([string]$src,[string]$dst,[hashtable]$state) {
    if (-not (Test-Path $dst)) { New-Item -ItemType Directory -Path $dst -Force | Out-Null }
    Get-ChildItem $src -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($src.Length).TrimStart('\')
        $dstPath = Join-Path $dst $rel
        $hash = Get-FileHashQuick $_.FullName
        $last = $state.files[$rel]
        $needsCopy = $true
        if ($last -and (Test-Path $dstPath)) {
            $dstHash = Get-FileHashQuick $dstPath
            if ($dstHash -eq $hash -and $last.hash -eq $hash) { $needsCopy = $false }
        }
        if ($needsCopy) {
            $dstDir = Split-Path $dstPath
            if (-not (Test-Path $dstDir)) { New-Item -ItemType Directory -Path $dstDir -Force | Out-Null }
            Copy-Item $_.FullName $dstPath -Force
            Write-Host "[REPL] Copied $rel"
        }
        $state.files[$rel] = @{ hash=$hash; size=$_.Length; mtime=$_.LastWriteTimeUtc.ToString('o') }
    }
    $srcFiles = (Get-ChildItem $src -Recurse -File | ForEach-Object { $_.FullName.Substring($src.Length).TrimStart('\') })
    Get-ChildItem $dst -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($dst.Length).TrimStart('\')
        if ($rel -notin $srcFiles) {
            Remove-Item $_.FullName -Force
            $state.files.Remove($rel)
            Write-Host "[REPL] Removed orphan $rel"
        }
    }
}

Write-Host "[REPLICATION] Source: $SourceDir -> Replica: $ReplicaDir"
while ($true) {
    $state = Load-State
    Sync-Directory $SourceDir $ReplicaDir $state
    Save-State $state
    Start-Sleep -Seconds $PollSeconds
}
