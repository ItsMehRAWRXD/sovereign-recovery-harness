#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Policy Engine - Declarative rule evaluation engine.
.DESCRIPTION
    Evaluates JSON policy rules against request contexts,
    supports allow/deny logic, conditions, and rule chaining.
#>
param(
    [string]$PolicyPath = 'C:\RawrXD\SovereignRecovery\policies.json'
)

function Load-Policies {
    if (Test-Path $PolicyPath) {
        try { return Get-Content $PolicyPath -Raw | ConvertFrom-Json } catch { return @() }
    }
    $defaultPolicies = @(
        @{ id='P1'; effect='allow'; resource='/api/status'; actions=@('GET'); principals=@('*') },
        @{ id='P2'; effect='deny';  resource='/api/admin/*'; actions=@('*'); principals=@('guest') }
    )
    $defaultPolicies | ConvertTo-Json -Depth 5 | Set-Content $PolicyPath -Encoding UTF8 -Force
    return $defaultPolicies
}
function Evaluate-Policy([hashtable]$context) {
    $policies = Load-Policies
    $decision = 'deny'
    foreach ($p in $policies) {
        $match = $true
        if ($p.resource -ne '*' -and $context.resource -notlike $p.resource) { $match = $false }
        if ($p.actions -and $p.actions[0] -ne '*' -and $context.action -notin $p.actions) { $match = $false }
        if ($p.principals -and $p.principals[0] -ne '*' -and $context.principal -notin $p.principals) { $match = $false }
        if ($p.conditions) {
            foreach ($c in $p.conditions) {
                $val = $context[$c.field]
                switch ($c.op) {
                    'eq' { if ($val -ne $c.value) { $match = $false } }
                    'ne' { if ($val -eq $c.value) { $match = $false } }
                    'gt' { if ($val -le $c.value) { $match = $false } }
                    'lt' { if ($val -ge $c.value) { $match = $false } }
                    'in' { if ($val -notin $c.values) { $match = $false } }
                }
            }
        }
        if ($match) { $decision = $p.effect }
    }
    return @{ decision=$decision; context=$context }
}
function Assert-Policy([hashtable]$context) {
    $result = Evaluate-Policy $context
    if ($result.decision -ne 'allow') {
        throw "Policy denied: $($context.action) on $($context.resource) for $($context.principal)"
    }
}

Export-ModuleMember -Function Evaluate-Policy,Assert-Policy
