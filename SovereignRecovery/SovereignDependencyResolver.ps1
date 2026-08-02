#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Dependency Resolver - Ordered module loader with cycle detection.
.DESCRIPTION
    Reads module manifests, resolves dependency DAG, detects cycles,
    and loads modules in topological order.
#>
param(
    [string]$ModuleDir = 'C:\RawrXD\SovereignRecovery'
)

function Get-ModuleManifests {
    Get-ChildItem $ModuleDir -Filter '*.ps1' | ForEach-Object {
        $name = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
        $deps = @()
        $content = Get-Content $_.FullName -Raw
        if ($content -match '#\s*DEPENDS:\s*(.+)') {
            $deps = $matches[1].Split(',').Trim()
        }
        [PSCustomObject]@{ name=$name; path=$_.FullName; deps=$deps }
    }
}
function Resolve-Order([array]$mods) {
    $visited = @{}
    $temp = @{}
    $order = [System.Collections.Generic.List[string]]::new()
    function Visit($mod) {
        if ($temp[$mod.name]) { throw "Circular dependency detected at $($mod.name)" }
        if ($visited[$mod.name]) { return }
        $temp[$mod.name] = $true
        foreach ($d in $mod.deps) {
            $depMod = $mods | Where-Object { $_.name -eq $d } | Select-Object -First 1
            if ($depMod) { Visit $depMod }
        }
        $temp.Remove($mod.name)
        $visited[$mod.name] = $true
        $order.Add($mod.name)
    }
    foreach ($m in $mods) { if (-not $visited[$m.name]) { Visit $m } }
    return $order
}
function Load-ModulesInOrder {
    $mods = Get-ModuleManifests
    $order = Resolve-Order $mods
    foreach ($n in $order) {
        $mod = $mods | Where-Object { $_.name -eq $n } | Select-Object -First 1
        Write-Host "[RESOLVER] Loading $n"
        . $mod.path
    }
    return $order
}
Load-ModulesInOrder
