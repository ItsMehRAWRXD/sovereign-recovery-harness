#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Notification Router - Multi-channel alert dispatch.
.DESCRIPTION
    Routes notifications to channels based on severity and rules.
    Supports file, webhook, email, and event log sinks.
#>
param(
    [string]$RulesPath = 'C:\RawrXD\SovereignRecovery\notify_rules.json'
)

$script:channels = [System.Collections.Generic.Dictionary[string,scriptblock]]::new()

function Register-Channel([string]$name,[scriptblock]$handler) {
    $script:channels[$name] = $handler
    Write-Host "[NOTIFY] Registered channel '$name'"
}
function Load-Rules {
    if (Test-Path $RulesPath) {
        try { return Get-Content $RulesPath -Raw | ConvertFrom-Json } catch { return @() }
    }
    return @(
        @{ severity='critical'; channels=@('file','webhook','eventlog') },
        @{ severity='warning';  channels=@('file','webhook') },
        @{ severity='info';     channels=@('file') }
    )
}
function Send-Notification([string]$severity,[string]$title,[string]$message,[hashtable]$meta=@{}) {
    $rules = Load-Rules
    $matched = $rules | Where-Object { $_.severity -eq $severity }
    if (-not $matched) { $matched = @(@{ channels=@('file') }) }
    foreach ($ch in $matched.channels) {
        if ($script:channels.ContainsKey($ch)) {
            try {
                & $script:channels[$ch] $severity $title $message $meta
            } catch {
                Write-Warning "[NOTIFY] Channel '$ch' failed: $($_.Exception.Message)"
            }
        }
    }
}

Register-Channel 'file' {
    param($sev,$title,$msg,$meta)
    $log = "C:\RawrXD\SovereignRecovery\notifications.log"
    $line = "[{0}] [{1}] {2}: {3}" -f ([datetime]::UtcNow.ToString('o')),$sev,$title,$msg
    Add-Content $log -Value $line -Encoding UTF8
}
Register-Channel 'webhook' {
    param($sev,$title,$msg,$meta)
    if ($meta.webhookUrl) {
        $body = @{ severity=$sev; title=$title; message=$msg; timestamp=[datetime]::UtcNow.ToString('o') } | ConvertTo-Json -Compress
        try { Invoke-RestMethod -Uri $meta.webhookUrl -Method POST -Body $body -ContentType 'application/json' -TimeoutSec 10 } catch {}
    }
}
Register-Channel 'eventlog' {
    param($sev,$title,$msg,$meta)
    $level = switch($sev) { 'critical' { 'Error' } 'warning' { 'Warning' } default { 'Information' } }
    Write-EventLog -LogName Application -Source 'SovereignRecovery' -EventId 1000 -EntryType $level -Message "$title`: $msg" -ErrorAction SilentlyContinue
}

Export-ModuleMember -Function Register-Channel,Send-Notification
