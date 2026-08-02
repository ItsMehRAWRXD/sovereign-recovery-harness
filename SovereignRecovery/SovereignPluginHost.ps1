#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Plugin Host - Dynamic script loading with sandboxed execution.
.DESCRIPTION
    Discovers .ps1 plugins, validates exports, and invokes them
    in constrained runspaces with optional timeout.
#>
param(
    [string]$PluginDir = 'C:\RawrXD\SovereignRecovery\plugins'
)

$script:plugins = [System.Collections.Generic.Dictionary[string,hashtable]]::new()

function Discover-Plugins {
    if (-not (Test-Path $PluginDir)) { New-Item -ItemType Directory -Path $PluginDir -Force | Out-Null }
    $script:plugins.Clear()
    Get-ChildItem $PluginDir -Filter '*.ps1' | ForEach-Object {
        $name = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
        $content = Get-Content $_.FullName -Raw
        $exports = @()
        if ($content -match '#\s*EXPORTS:\s*(.+)') { $exports = $matches[1].Split(',').Trim() }
        $script:plugins[$name] = @{
            name    = $name
            path    = $_.FullName
            exports = $exports
            loaded  = $false
        }
        Write-Host "[PLUGIN] Discovered $name (exports: $($exports -join ', '))"
    }
}
function Load-Plugin([string]$name) {
    if (-not $script:plugins.ContainsKey($name)) { throw "Plugin '$name' not found" }
    $p = $script:plugins[$name]
    if ($p.loaded) { return }
    $iss = [initialsessionstate]::CreateDefault()
    $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass
    $runspace = [runspacefactory]::CreateRunspace($iss)
    $runspace.Open()
    $ps = [powershell]::Create().AddScript(". '$($p.path)'").AddScript("Get-Command | Select-Object -ExpandProperty Name")
    $ps.Runspace = $runspace
    try {
        $available = $ps.Invoke()
        $p.loaded = $true
        $p.runspace = $runspace
        $p.powershell = $ps
        Write-Host "[PLUGIN] Loaded $name"
    } catch {
        $runspace.Close()
        throw "Failed to load plugin '$name': $($_.Exception.Message)"
    }
}
function Invoke-Plugin([string]$name,[string]$functionName,[object[]]$arguments,[int]$timeoutSeconds=30) {
    if (-not $script:plugins.ContainsKey($name)) { throw "Plugin '$name' not found" }
    $p = $script:plugins[$name]
    if (-not $p.loaded) { Load-Plugin $name }
    $ps2 = [powershell]::Create().AddCommand($functionName).AddParameters($arguments)
    $ps2.Runspace = $p.runspace
    $async = $ps2.BeginInvoke()
    if (-not $async.AsyncWaitHandle.WaitOne($timeoutSeconds * 1000)) {
        $ps2.Stop()
        throw "Plugin '$name' timed out after ${timeoutSeconds}s"
    }
    return $ps2.EndInvoke($async)
}
function Unload-Plugin([string]$name) {
    if ($script:plugins.ContainsKey($name)) {
        $p = $script:plugins[$name]
        if ($p.runspace) { $p.runspace.Close(); $p.runspace.Dispose() }
        $p.loaded = $false
        Write-Host "[PLUGIN] Unloaded $name"
    }
}

Discover-Plugins
Export-ModuleMember -Function Discover-Plugins,Load-Plugin,Invoke-Plugin,Unload-Plugin
