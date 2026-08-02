#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Trace Collector - Distributed trace ID propagation.
.DESCRIPTION
    Generates trace IDs, spans, and correlates logs across
    service boundaries for end-to-end request tracking.
#>
param(
    [string]$TraceLogPath = 'C:\RawrXD\SovereignRecovery\traces.jsonl'
)

$script:currentTrace = $null
$script:currentSpan = $null

function New-TraceId { return [Guid]::NewGuid().ToString('N') }
function New-SpanId { return [Convert]::ToBase64String([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(8)) }
function Start-Trace([string]$traceId,[string]$operation) {
    if (-not $traceId) { $traceId = New-TraceId }
    $script:currentTrace = $traceId
    $script:currentSpan = New-SpanId
    $entry = @{
        traceId    = $traceId
        spanId     = $script:currentSpan
        parentId   = $null
        operation  = $operation
        startTime  = [datetime]::UtcNow.ToString('o')
        endTime    = $null
        status     = 'running'
        hostname   = $env:COMPUTERNAME
        pid        = $PID
    }
    $entry | ConvertTo-Json -Compress | Add-Content $TraceLogPath -Encoding UTF8
    return @{ traceId=$traceId; spanId=$script:currentSpan }
}
function Start-ChildSpan([string]$operation,[string]$parentSpanId) {
    $spanId = New-SpanId
    $entry = @{
        traceId    = $script:currentTrace
        spanId     = $spanId
        parentId   = $parentSpanId
        operation  = $operation
        startTime  = [datetime]::UtcNow.ToString('o')
        endTime    = $null
        status     = 'running'
        hostname   = $env:COMPUTERNAME
        pid        = $PID
    }
    $entry | ConvertTo-Json -Compress | Add-Content $TraceLogPath -Encoding UTF8
    return @{ traceId=$script:currentTrace; spanId=$spanId }
}
function End-Span([string]$spanId,[string]$status='ok',[string]$errorMsg='') {
    if (-not (Test-Path $TraceLogPath)) { return }
    $lines = Get-Content $TraceLogPath
    $newLines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $lines) {
        $obj = $line | ConvertFrom-Json
        if ($obj.spanId -eq $spanId -and -not $obj.endTime) {
            $obj.endTime = [datetime]::UtcNow.ToString('o')
            $obj.status = $status
            if ($errorMsg) { $obj.error = $errorMsg }
            $newLines.Add(($obj | ConvertTo-Json -Compress))
        } else {
            $newLines.Add($line)
        }
    }
    $newLines | Set-Content $TraceLogPath -Encoding UTF8
}
function Get-Trace([string]$traceId) {
    if (-not (Test-Path $TraceLogPath)) { return @() }
    return Get-Content $TraceLogPath | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.traceId -eq $traceId }
}

Export-ModuleMember -Function Start-Trace,Start-ChildSpan,End-Span,Get-Trace,New-TraceId
