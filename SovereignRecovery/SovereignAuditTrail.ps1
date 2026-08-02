#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Audit Trail - Tamper-evident event logging with chain hashing.
.DESCRIPTION
    Appends events to a JSONL log where each entry includes
    a SHA-256 chain hash linking to the previous record.
#>
param(
    [string]$AuditPath = 'C:\RawrXD\SovereignRecovery\audit.jsonl',
    [string]$Category  = 'GENERAL',
    [string]$Message   = ''
)

function Get-LastHash {
    if (-not (Test-Path $AuditPath)) { return '0'*64 }
    $last = Get-Content $AuditPath | Select-Object -Last 1
    if (-not $last) { return '0'*64 }
    try { return ($last | ConvertFrom-Json).chainHash } catch { return '0'*64 }
}
function Write-AuditEvent([string]$cat,[string]$msg,[hashtable]$extra=@{}) {
    $dir = Split-Path $AuditPath
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $prev = Get-LastHash
    $payload = @{
        timestamp = [datetime]::UtcNow.ToString('o')
        category  = $cat
        message   = $msg
        hostname  = $env:COMPUTERNAME
        pid       = $PID
    }
    foreach ($k in $extra.Keys) { $payload[$k] = $extra[$k] }
    $json = $payload | ConvertTo-Json -Compress
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($prev + $json)
    $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLower()
    $sha.Dispose()
    $payload.chainHash = $hash
    $payload | ConvertTo-Json -Compress | Add-Content $AuditPath -Encoding UTF8
    Write-Host "[AUDIT] [$cat] $msg"
}
function Verify-AuditChain {
    if (-not (Test-Path $AuditPath)) { Write-Host "No audit log found"; return }
    $lines = Get-Content $AuditPath
    $prevHash = '0'*64
    $ok = 0; $fail = 0
    foreach ($line in $lines) {
        $entry = $line | ConvertFrom-Json
        $test = $entry.PSObject.Copy()
        $test.PSObject.Properties.Remove('chainHash')
        $json = $test | ConvertTo-Json -Compress
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($prevHash + $json)
        $expected = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLower()
        $sha.Dispose()
        if ($expected -eq $entry.chainHash) { $ok++ } else { $fail++; Write-Warning "Chain break at $($entry.timestamp)" }
        $prevHash = $entry.chainHash
    }
    Write-Host "Audit chain verified: $ok OK, $fail FAILED"
}

if ($Message) {
    Write-AuditEvent $Category $Message
} else {
    Write-AuditEvent 'SYSTEM' 'Audit trail initialized'
}
