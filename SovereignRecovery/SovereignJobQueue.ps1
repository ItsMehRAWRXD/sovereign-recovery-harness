#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Job Queue - Persistent FIFO queue with priority support.
.DESCRIPTION
    Stores jobs in JSONL files, supports enqueue/dequeue/peek,
    priority levels, and dead-letter archiving for failed jobs.
#>
param(
    [string]$QueuePath    = 'C:\RawrXD\SovereignRecovery\job_queue.jsonl',
    [string]$DeadLetterPath= 'C:\RawrXD\SovereignRecovery\dead_letter.jsonl',
    [int]$MaxRetries      = 3
)

function Ensure-QueueDir {
    $dir = Split-Path $QueuePath
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
}
function Enqueue-Job([hashtable]$job,[int]$priority=0) {
    Ensure-QueueDir
    $entry = @{
        id        = [Guid]::NewGuid().ToString()
        priority  = $priority
        payload   = $job
        status    = 'pending'
        enqueuedAt= [datetime]::UtcNow.ToString('o')
        attempts  = 0
    }
    $entry | ConvertTo-Json -Compress | Add-Content $QueuePath -Encoding UTF8
    return $entry.id
}
function Dequeue-Job {
    Ensure-QueueDir
    if (-not (Test-Path $QueuePath)) { return $null }
    $lines = Get-Content $QueuePath
    $pending = $lines | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.status -eq 'pending' -and $_.attempts -lt $MaxRetries }
    $next = $pending | Sort-Object -Property priority -Descending | Select-Object -First 1
    if (-not $next) { return $null }
    $next.status = 'active'
    $next.attempts++
    $next.startedAt = [datetime]::UtcNow.ToString('o')
    $newLines = $lines | ForEach-Object {
        $obj = $_ | ConvertFrom-Json
        if ($obj.id -eq $next.id) { $next | ConvertTo-Json -Compress } else { $_ }
    }
    $newLines | Set-Content $QueuePath -Encoding UTF8
    return $next
}
function Complete-Job([string]$jobId,[bool]$success=$true,[string]$errorMsg='') {
    if (-not (Test-Path $QueuePath)) { return }
    $lines = Get-Content $QueuePath
    $newLines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $lines) {
        $obj = $line | ConvertFrom-Json
        if ($obj.id -eq $jobId) {
            if ($success) {
                $obj.status = 'completed'
                $obj.completedAt = [datetime]::UtcNow.ToString('o')
                $newLines.Add(($obj | ConvertTo-Json -Compress))
            } else {
                if ($obj.attempts -ge $MaxRetries) {
                    $obj.status = 'dead'
                    $obj.error = $errorMsg
                    $obj | ConvertTo-Json -Compress | Add-Content $DeadLetterPath -Encoding UTF8
                    Write-Warning "[QUEUE] Job $jobId moved to dead letter"
                } else {
                    $obj.status = 'pending'
                    $newLines.Add(($obj | ConvertTo-Json -Compress))
                }
            }
        } else {
            $newLines.Add($line)
        }
    }
    $newLines | Set-Content $QueuePath -Encoding UTF8
}
function Get-QueueStats {
    if (-not (Test-Path $QueuePath)) { return @{ total=0; pending=0; active=0; completed=0; dead=0 } }
    $jobs = Get-Content $QueuePath | ForEach-Object { $_ | ConvertFrom-Json }
    return @{
        total     = $jobs.Count
        pending   = ($jobs | Where-Object { $_.status -eq 'pending' }).Count
        active    = ($jobs | Where-Object { $_.status -eq 'active' }).Count
        completed = ($jobs | Where-Object { $_.status -eq 'completed' }).Count
        dead      = ($jobs | Where-Object { $_.status -eq 'dead' }).Count
    }
}

Export-ModuleMember -Function Enqueue-Job,Dequeue-Job,Complete-Job,Get-QueueStats
