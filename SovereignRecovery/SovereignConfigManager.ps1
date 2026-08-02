#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Config Manager - Hierarchical configuration with environment overlays.
.DESCRIPTION
    Loads base config JSON, applies environment-specific overrides,
    validates required keys, and exposes Get/Set commands.
#>
param(
    [string]$BaseConfigPath  = 'C:\RawrXD\SovereignRecovery\config.base.json',
    [string]$EnvConfigPath   = 'C:\RawrXD\SovereignRecovery\config.env.json',
    [string]$RuntimePath     = 'C:\RawrXD\SovereignRecovery\config.runtime.json'
)

function Load-Config {
    $merged = @{}
    if (Test-Path $BaseConfigPath) {
        try { $base = Get-Content $BaseConfigPath -Raw | ConvertFrom-Json -AsHashtable; $merged = $base } catch {}
    }
    if (Test-Path $EnvConfigPath) {
        try {
            $env = Get-Content $EnvConfigPath -Raw | ConvertFrom-Json -AsHashtable
            foreach ($k in $env.Keys) { $merged[$k] = $env[$k] }
        } catch {}
    }
    if (Test-Path $RuntimePath) {
        try {
            $rt = Get-Content $RuntimePath -Raw | ConvertFrom-Json -AsHashtable
            foreach ($k in $rt.Keys) { $merged[$k] = $rt[$k] }
        } catch {}
    }
    return $merged
}
function Save-Runtime([hashtable]$cfg) {
    $cfg | ConvertTo-Json -Depth 5 | Set-Content $RuntimePath -Encoding UTF8
}
function Get-ConfigValue([string]$key,[object]$default=$null) {
    $cfg = Load-Config
    if ($cfg.ContainsKey($key)) { return $cfg[$key] }
    return $default
}
function Set-ConfigValue([string]$key,[object]$value) {
    $cfg = Load-Config
    $cfg[$key] = $value
    Save-Runtime $cfg
    Write-Host "[CONFIG] Set $key = $value"
}
function Test-RequiredKeys([string[]]$keys) {
    $cfg = Load-Config
    $missing = $keys | Where-Object { -not $cfg.ContainsKey($_) }
    if ($missing) {
        throw "Missing required config keys: $($missing -join ', ')"
    }
}

Export-ModuleMember -Function Get-ConfigValue,Set-ConfigValue,Test-RequiredKeys,Load-Config
