#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Feature Flags - Runtime toggle system with targeting rules.
.DESCRIPTION
    Evaluates feature flags based on user segments, percentages,
    and time windows without requiring code deployments.
#>
param(
    [string]$FlagsPath = 'C:\RawrXD\SovereignRecovery\feature_flags.json'
)

function Load-Flags {
    if (Test-Path $FlagsPath) {
        try { return Get-Content $FlagsPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ flags=@{} } }
    }
    return @{ flags = @{} }
}
function Save-Flags([hashtable]$f) {
    $f | ConvertTo-Json -Depth 5 | Set-Content $FlagsPath -Encoding UTF8
}
function Set-Flag([string]$name,[bool]$enabled,[hashtable]$rules=@{}) {
    $f = Load-Flags
    $f.flags[$name] = @{ enabled=$enabled; rules=$rules; updatedAt=[datetime]::UtcNow.ToString('o') }
    Save-Flags $f
}
function Test-Flag([string]$name,[hashtable]$context=@{}) {
    $f = Load-Flags
    if (-not $f.flags.ContainsKey($name)) { return $false }
    $flag = $f.flags[$name]
    if (-not $flag.enabled) { return $false }
    if ($flag.rules.percentage) {
        $hash = [System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes($context.userId + $name))
        $val = [BitConverter]::ToUInt16($hash,0) % 100
        if ($val -ge $flag.rules.percentage) { return $false }
    }
    if ($flag.rules.users -and $context.userId -notin $flag.rules.users) { return $false }
    if ($flag.rules.startTime -and [datetime]::UtcNow -lt [datetime]::Parse($flag.rules.startTime)) { return $false }
    if ($flag.rules.endTime -and [datetime]::UtcNow -gt [datetime]::Parse($flag.rules.endTime)) { return $false }
    return $true
}
function Get-AllFlags {
    return (Load-Flags).flags
}

Export-ModuleMember -Function Set-Flag,Test-Flag,Get-AllFlags
