#Requires -Version 7.2
<#
.SYNOPSIS
    Sovereign Data Pipeline - ETL processing with stage chaining.
.DESCRIPTION
    Reads from sources, applies transforms, filters, and writes
    to sinks. Supports backpressure and checkpointing.
#>
param(
    [string]$PipelineConfig = 'C:\RawrXD\SovereignRecovery\pipeline_config.json',
    [string]$CheckpointPath = 'C:\RawrXD\SovereignRecovery\pipeline_checkpoint.json'
)

function Load-Config {
    if (Test-Path $PipelineConfig) {
        try { return Get-Content $PipelineConfig -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ stages=@() } }
    }
    $defaultConfig = @{ stages = @(
        @{ name='extract'; type='file'; path='C:\RawrXD\SovereignRecovery\telemetry.jsonl' },
        @{ name='transform'; type='filter'; condition='{ $_.metric -eq "cpu_percent" }' },
        @{ name='load'; type='file'; path='C:\RawrXD\SovereignRecovery\cpu_metrics.jsonl' }
    )}
    $defaultConfig | ConvertTo-Json -Depth 5 | Set-Content $PipelineConfig -Encoding UTF8 -Force
    return $defaultConfig
}
function Load-Checkpoint {
    if (Test-Path $CheckpointPath) {
        try { return Get-Content $CheckpointPath -Raw | ConvertFrom-Json -AsHashtable } catch { return @{ offset=0 } }
    }
    return @{ offset = 0 }
}
function Save-Checkpoint([hashtable]$cp) {
    $cp | ConvertTo-Json -Depth 3 | Set-Content $CheckpointPath -Encoding UTF8
}
function Extract-Source([hashtable]$stage,[int]$offset) {
    if ($stage.type -eq 'file' -and (Test-Path $stage.path)) {
        $lines = Get-Content $stage.path
        return $lines | Select-Object -Skip $offset | ForEach-Object { $_ | ConvertFrom-Json }
    }
    return @()
}
function Apply-Transform([hashtable]$stage,[array]$data) {
    switch ($stage.type) {
        'filter' {
            $sb = [scriptblock]::Create($stage.condition)
            return $data | Where-Object { & $sb $_ }
        }
        'map' {
            $sb = [scriptblock]::Create($stage.expression)
            return $data | ForEach-Object { & $sb $_ }
        }
        'aggregate' {
            $sb = [scriptblock]::Create($stage.expression)
            return @(& $sb $data)
        }
        default { return $data }
    }
}
function Write-Sink([hashtable]$stage,[array]$data) {
    if ($stage.type -eq 'file') {
        $dir = Split-Path $stage.path
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        foreach ($d in $data) {
            $d | ConvertTo-Json -Compress | Add-Content $stage.path -Encoding UTF8
        }
    }
}
function Run-Pipeline {
    $cfg = Load-Config
    $cp = Load-Checkpoint
    $data = Extract-Source $cfg.stages[0] $cp.offset
    $processed = 0
    foreach ($s in $cfg.stages | Select-Object -Skip 1) {
        if ($s.type -in 'filter','map','aggregate') {
            $data = Apply-Transform $s $data
        } elseif ($s.type -eq 'file') {
            Write-Sink $s $data
        }
    }
    $cp.offset += $data.Count
    Save-Checkpoint $cp
    Write-Host "[PIPELINE] Processed $($data.Count) records, offset now $($cp.offset)"
}
Run-Pipeline
