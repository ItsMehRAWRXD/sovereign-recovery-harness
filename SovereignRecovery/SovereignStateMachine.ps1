#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign State Machine - Finite state engine with transition guards.
.DESCRIPTION
    Defines states, transitions, entry/exit actions, and guard conditions
    for orchestrating complex multi-step recovery workflows.
#>
param()

$script:states = @{}
$script:currentState = $null
$script:context = @{}

function Add-State([string]$name,[scriptblock]$onEnter=$null,[scriptblock]$onExit=$null) {
    $script:states[$name] = @{
        name    = $name
        onEnter = $onEnter
        onExit  = $onExit
        transitions = [System.Collections.Generic.List[hashtable]]::new()
    }
}
function Add-Transition([string]$from,[string]$to,[string]$event,[scriptblock]$guard=$null,[scriptblock]$action=$null) {
    if (-not $script:states.ContainsKey($from)) { throw "State '$from' not defined" }
    $script:states[$from].transitions.Add(@{
        to     = $to
        event  = $event
        guard  = $guard
        action = $action
    })
}
function Send-Event([string]$event,[object]$payload=$null) {
    if (-not $script:currentState) { throw "State machine not initialized" }
    $state = $script:states[$script:currentState]
    foreach ($t in $state.transitions) {
        if ($t.event -eq $event) {
            $guardOk = $true
            if ($t.guard) { try { $guardOk = & $t.guard $payload } catch { $guardOk = $false } }
            if ($guardOk) {
                if ($state.onExit) { & $state.onExit }
                if ($t.action) { & $t.action $payload }
                $script:currentState = $t.to
                $newState = $script:states[$script:currentState]
                if ($newState.onEnter) { & $newState.onEnter }
                Write-Host "[STATE] ${event}: $($state.name) -> $($newState.name)"
                return $true
            }
        }
    }
    Write-Warning "[STATE] Event '$event' rejected in state '$($script:currentState)'"
    return $false
}
function Set-InitialState([string]$name) {
    if (-not $script:states.ContainsKey($name)) { throw "State '$name' not defined" }
    $script:currentState = $name
    $s = $script:states[$name]
    if ($s.onEnter) { & $s.onEnter }
    Write-Host "[STATE] Initial state: $name"
}
function Get-CurrentState { return $script:currentState }
function Get-StateContext { return $script:context }
function Set-StateContext([string]$key,[object]$value) { $script:context[$key] = $value }

Export-ModuleMember -Function Add-State,Add-Transition,Send-Event,Set-InitialState,Get-CurrentState,Get-StateContext,Set-StateContext
