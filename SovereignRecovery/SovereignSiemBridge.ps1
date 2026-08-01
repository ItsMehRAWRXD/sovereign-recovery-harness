# ==============================================================================
# SECTION 17: ELEVATED PROCESS INGESTION BYPASS & NON-ADMINISTRATIVE BRIDGE
# ==============================================================================
Write-Host "`n[SIEM_BRIDGE] Initializing file-based local logging bridge sink..." -ForegroundColor Cyan

$LocalSiemLog = "C:\RawrXD\sovereign_local_siem.log"

$LogPayload = [PSCustomObject]@{
    TimestampUtc = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss.fff")
    ProcessId = $PID
    Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    EngineState = "PASSING"
    ChannelMode = "FILE_SINK_FALLBACK"
}

try {
    $JsonString = $LogPayload | ConvertTo-Json -Compress
    Add-Content -Path $LocalSiemLog -Value $JsonString -Encoding utf8 -ErrorAction Stop
    Write-Host "[SIEM_BRIDGE] System audit trail written safely to file channel." -ForegroundColor Green
    Write-Host "  -> Targeted Sink Location: $LocalSiemLog" -ForegroundColor Gray
}
catch {
    Write-Host "CRITICAL HARDWARE EXCEPTION: Failed to write to the file log sink: $_" -ForegroundColor Red
}

Write-Host "`n[SIEM_BRIDGE] Reading the latest tracking footprints from the file sink:" -ForegroundColor Yellow
if (Test-Path $LocalSiemLog) {
    Get-Content -Path $LocalSiemLog -Tail 1 | ForEach-Object {
        $ParsedLine = ConvertFrom-Json -InputObject $_
        Write-Host "  * [$($ParsedLine.TimestampUtc)] Identity: $($ParsedLine.Identity) | Mode: $($ParsedLine.ChannelMode)" -ForegroundColor Gray
    }
}