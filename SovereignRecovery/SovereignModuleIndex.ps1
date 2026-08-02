#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Module Index - Central registry and loader for all modules.
.DESCRIPTION
    Discovers all Sovereign*.ps1 modules, resolves dependencies,
    and exposes a unified Import-SovereignModule command.
#>
param(
    [string]$BaseDir = 'C:\RawrXD\SovereignRecovery'
)

$script:modules = [System.Collections.Generic.Dictionary[string,hashtable]]::new()
$script:loaded = [System.Collections.Generic.HashSet[string]]::new()

function Discover-Modules {
    $script:modules.Clear()
    Get-ChildItem $BaseDir -Filter 'Sovereign*.ps1' | ForEach-Object {
        $name = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
        $deps = @()
        $content = Get-Content $_.FullName -Raw
        if ($content -match '#\s*DEPENDS:\s*(.+)') { $deps = $matches[1].Split(',').Trim() }
        $script:modules[$name] = @{
            name = $name
            path = $_.FullName
            deps = $deps
        }
    }
}
function Import-SovereignModule([string]$name) {
    if ($script:loaded.Contains($name)) { return }
    if (-not $script:modules.ContainsKey($name)) { throw "Module '$name' not found" }
    $mod = $script:modules[$name]
    foreach ($d in $mod.deps) { Import-SovereignModule $d }
    . $mod.path
    $script:loaded.Add($name) | Out-Null
    Write-Host "[INDEX] Loaded $name"
}
function Import-AllModules {
    foreach ($k in $script:modules.Keys | Sort-Object) {
        Import-SovereignModule $k
    }
}
function Get-ModuleList {
    return $script:modules.Values | ForEach-Object { $_.name }
}

Discover-Modules
Export-ModuleMember -Function Import-SovereignModule,Import-AllModules,Get-ModuleList,Discover-Modules
