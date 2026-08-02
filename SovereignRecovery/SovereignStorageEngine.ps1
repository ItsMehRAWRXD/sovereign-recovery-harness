#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Storage Engine - Key-value and blob persistence layer.
.DESCRIPTION
    Provides Get/Set/Delete for typed values and binary blobs
    with automatic serialization and file-based persistence.
#>
param(
    [string]$DataDir = 'C:\RawrXD\SovereignRecovery\data'
)

function Ensure-DataDir {
    if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }
}
function Get-StorePath([string]$key) {
    $safe = [System.IO.Path]::GetFileName($key)
    return Join-Path $DataDir "$safe.json"
}
function Set-Value([string]$key,[object]$value,[string]$type='auto') {
    Ensure-DataDir
    $path = Get-StorePath $key
    $wrapper = @{
        key       = $key
        type      = if ($type -eq 'auto') { $value.GetType().Name } else { $type }
        value     = $value
        updatedAt = [datetime]::UtcNow.ToString('o')
    }
    $wrapper | ConvertTo-Json -Depth 5 | Set-Content $path -Encoding UTF8
}
function Get-Value([string]$key,[object]$default=$null) {
    $path = Get-StorePath $key
    if (-not (Test-Path $path)) { return $default }
    try {
        $wrapper = Get-Content $path -Raw | ConvertFrom-Json
        return $wrapper.value
    } catch { return $default }
}
function Remove-Value([string]$key) {
    $path = Get-StorePath $key
    if (Test-Path $path) { Remove-Item $path -Force }
}
function Set-Blob([string]$key,[byte[]]$data) {
    Ensure-DataDir
    $path = Join-Path $DataDir "$key.bin"
    [System.IO.File]::WriteAllBytes($path,$data)
    Set-Value "$key.meta" @{ size=$data.Length; path=$path; updatedAt=[datetime]::UtcNow.ToString('o') }
}
function Get-Blob([string]$key) {
    $meta = Get-Value "$key.meta"
    if (-not $meta) { return $null }
    $path = $meta.path
    if (Test-Path $path) { return [System.IO.File]::ReadAllBytes($path) }
    return $null
}
function Get-AllKeys {
    Ensure-DataDir
    return Get-ChildItem $DataDir -Filter '*.json' | ForEach-Object {
        [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
    }
}

Export-ModuleMember -Function Set-Value,Get-Value,Remove-Value,Set-Blob,Get-Blob,Get-AllKeys
