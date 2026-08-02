#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Patch Manager - Applies and rolls back file patches.
.DESCRIPTION
    Reads patch manifests, backs up originals, applies replacements,
    and supports atomic rollback to previous state.
#>
param(
    [string]$PatchDir     = 'C:\RawrXD\SovereignRecovery\patches',
    [string]$RollbackDir  = 'C:\RawrXD\SovereignRecovery\rollback',
    [string]$ManifestPath = 'C:\RawrXD\SovereignRecovery\patch_manifest.json'
)

function Load-Manifest {
    if (Test-Path $ManifestPath) {
        try { return Get-Content $ManifestPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ applied=@() } }
    }
    return @{ applied = @() }
}
function Save-Manifest([hashtable]$m) {
    $m | ConvertTo-Json -Depth 5 | Set-Content $ManifestPath -Encoding UTF8
}
function Apply-Patch([string]$patchFile) {
    $patch = Get-Content $patchFile -Raw | ConvertFrom-Json
    $target = $patch.targetPath
    if (-not (Test-Path $target)) { throw "Target not found: $target" }
    if (-not (Test-Path $RollbackDir)) { New-Item -ItemType Directory -Path $RollbackDir -Force | Out-Null }
    $backup = Join-Path $RollbackDir ("{0}_{1}.bak" -f ([System.IO.Path]::GetFileName($target)),[datetime]::UtcNow.ToString('yyyyMMddHHmmss'))
    Copy-Item $target $backup -Force
    switch ($patch.type) {
        'replace' {
            $content = Get-Content $target -Raw
            $content = $content.Replace($patch.oldValue,$patch.newValue)
            Set-Content $target -Value $content -Encoding UTF8 -NoNewline
        }
        'file' {
            Copy-Item $patch.sourcePath $target -Force
        }
        'script' {
            [scriptblock]::Create($patch.script).Invoke()
        }
    }
    $manifest = Load-Manifest
    $manifest.applied += @{
        patchFile = $patchFile
        target    = $target
        backup    = $backup
        appliedAt = [datetime]::UtcNow.ToString('o')
    }
    Save-Manifest $manifest
    Write-Host "[PATCH] Applied $patchFile to $target"
}
function Rollback-Last {
    $manifest = Load-Manifest
    if ($manifest.applied.Count -eq 0) { Write-Host "No patches to rollback"; return }
    $last = $manifest.applied | Select-Object -Last 1
    Copy-Item $last.backup $last.target -Force
    $manifest.applied = $manifest.applied[0..($manifest.applied.Count-2)]
    Save-Manifest $manifest
    Write-Host "[ROLLBACK] Restored $($last.target) from $($last.backup)"
}

if (-not (Test-Path $PatchDir)) { New-Item -ItemType Directory -Path $PatchDir -Force | Out-Null }
Get-ChildItem $PatchDir -Filter '*.json' | ForEach-Object {
    Apply-Patch $_.FullName
}
