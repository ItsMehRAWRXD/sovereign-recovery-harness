#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Rate Limiter - Token bucket and sliding window throttling.
.DESCRIPTION
    Tracks request rates per key. Supports token-bucket and fixed-window
    algorithms with configurable burst and refill rates.
#>
param()

$script:buckets = [System.Collections.Generic.Dictionary[string,hashtable]]::new()

function New-RateLimit([string]$key,[int]$maxTokens=100,[int]$refillPerSecond=10,[string]$algorithm='token_bucket') {
    $script:buckets[$key] = @{
        key            = $key
        algorithm      = $algorithm
        maxTokens      = $maxTokens
        refillPerSecond= $refillPerSecond
        tokens         = $maxTokens
        lastRefill     = [datetime]::UtcNow
        windowStart    = [datetime]::UtcNow
        windowCount    = 0
    }
}
function Test-RateLimit([string]$key,[int]$cost=1) {
    if (-not $script:buckets.ContainsKey($key)) { New-RateLimit $key }
    $b = $script:buckets[$key]
    $now = [datetime]::UtcNow
    if ($b.algorithm -eq 'token_bucket') {
        $elapsed = ($now - $b.lastRefill).TotalSeconds
        $b.tokens = [math]::Min($b.maxTokens,$b.tokens + $elapsed * $b.refillPerSecond)
        $b.lastRefill = $now
        if ($b.tokens -ge $cost) {
            $b.tokens -= $cost
            return @{ allowed=$true; remaining=[math]::Floor($b.tokens); resetAfter=[math]::Ceiling(($b.maxTokens - $b.tokens) / $b.refillPerSecond) }
        }
        return @{ allowed=$false; remaining=0; resetAfter=[math]::Ceiling(($cost - $b.tokens) / $b.refillPerSecond) }
    } else {
        $windowSeconds = [math]::Max(1,[math]::Floor($b.maxTokens / $b.refillPerSecond))
        if (($now - $b.windowStart).TotalSeconds -ge $windowSeconds) {
            $b.windowStart = $now
            $b.windowCount = 0
        }
        $b.windowCount += $cost
        if ($b.windowCount -le $b.maxTokens) {
            return @{ allowed=$true; remaining=$b.maxTokens - $b.windowCount; resetAfter=$windowSeconds - [math]::Floor(($now - $b.windowStart).TotalSeconds) }
        }
        return @{ allowed=$false; remaining=0; resetAfter=$windowSeconds - [math]::Floor(($now - $b.windowStart).TotalSeconds) }
    }
}
function Get-RateLimitState([string]$key) {
    if ($script:buckets.ContainsKey($key)) { return $script:buckets[$key] }
    return $null
}

Export-ModuleMember -Function New-RateLimit,Test-RateLimit,Get-RateLimitState
