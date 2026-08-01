Write-Host "`n[SIEM_BRIDGE] Initializing file-based local logging sink..." -ForegroundColor Cyan

$LocalSiemLog = "C:\RawrXD\sovereign_local_siem.log"

$LogPayload = [PSCustomObject]@{
    TimestampUtc = [DateTime]::UtcNow.ToString("yyyy-MM-dd HH:mm:ss.fff")
    ProcessId    = $PID
    Identity     = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    EngineState  = "PASSING"
    ChannelMode  = "FILE_SINK_FALLBACK"
}

try {
    $JsonString = $LogPayload | ConvertTo-Json -Compress
    Add-Content -Path $LocalSiemLog -Value $JsonString -Encoding utf8 -ErrorAction Stop
    Write-Host "[SIEM_BRIDGE] Audit trail written to file channel." -ForegroundColor Green
    Write-Host "  -> Target: $LocalSiemLog" -ForegroundColor Gray
} catch {
    Write-Host "CRITICAL: Failed to write SIEM log: $_" -ForegroundColor Red
}

if (Test-Path $LocalSiemLog) {
    Write-Host "`n[SIEM_BRIDGE] Latest tracking footprints:" -ForegroundColor Yellow
    Get-Content -Path $LocalSiemLog -Tail 1 | ForEach-Object {
        $Parsed = ConvertFrom-Json -InputObject $_
        Write-Host "  * [$($Parsed.TimestampUtc)] Identity: $($Parsed.Identity) | Mode: $($Parsed.ChannelMode)" -ForegroundColor Gray
    }
}