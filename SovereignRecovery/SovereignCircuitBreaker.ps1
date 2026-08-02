#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Circuit Breaker - Fault tolerance wrapper for operations.
.DESCRIPTION
    Tracks failure rates. Opens circuit after threshold, half-opens
    after timeout, and closes on success. Prevents cascade failures.
#>
param()

$script:breakers = [System.Collections.Generic.Dictionary[string,hashtable]]::new()

function New-CircuitBreaker([string]$name,[int]$failureThreshold=5,[int]$timeoutSeconds=60) {
    $script:breakers[$name] = @{
        name             = $name
        state            = 'CLOSED'
        failures         = 0
        failureThreshold = $failureThreshold
        timeoutSeconds   = $timeoutSeconds
        lastFailureTime  = $null
        successCount     = 0
    }
}
function Invoke-CircuitBreaker([string]$name,[scriptblock]$action) {
    if (-not $script:breakers.ContainsKey($name)) { New-CircuitBreaker $name }
    $cb = $script:breakers[$name]
    if ($cb.state -eq 'OPEN') {
        $elapsed = ([datetime]::UtcNow - $cb.lastFailureTime).TotalSeconds
        if ($elapsed -ge $cb.timeoutSeconds) {
            $cb.state = 'HALF_OPEN'
            $cb.failures = 0
            Write-Host "[CB] $name half-open"
        } else {
            throw "Circuit '$name' is OPEN"
        }
    }
    try {
        $result = & $action
        if ($cb.state -eq 'HALF_OPEN') {
            $cb.successCount++
            if ($cb.successCount -ge 3) {
                $cb.state = 'CLOSED'
                $cb.failures = 0
                $cb.successCount = 0
                Write-Host "[CB] $name closed"
            }
        } else {
            $cb.failures = [math]::Max(0,$cb.failures - 1)
        }
        return $result
    } catch {
        $cb.failures++
        $cb.lastFailureTime = [datetime]::UtcNow
        if ($cb.failures -ge $cb.failureThreshold) {
            $cb.state = 'OPEN'
            Write-Warning "[CB] $name OPEN after $($cb.failures) failures"
        }
        throw
    }
}
function Get-CircuitState([string]$name) {
    if ($script:breakers.ContainsKey($name)) { return $script:breakers[$name] }
    return $null
}
function Reset-Circuit([string]$name) {
    if ($script:breakers.ContainsKey($name)) {
        $script:breakers[$name].state = 'CLOSED'
        $script:breakers[$name].failures = 0
        $script:breakers[$name].successCount = 0
    }
}

Export-ModuleMember -Function New-CircuitBreaker,Invoke-CircuitBreaker,Get-CircuitState,Reset-Circuit
