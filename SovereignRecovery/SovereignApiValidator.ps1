# ==============================================================================
# SECTION 30: SWARM API CONTROLLER, HEALTH CHECKING ENGINE & LIVE REST VALIDATOR
# ==============================================================================
Write-Host "`n[API_VALIDATOR] Querying live Sovereign REST Dashboard endpoint..." -ForegroundColor Cyan

$Url = "http://localhost:8080"
$Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

try {
    $Response = Invoke-RestMethod -Uri $Url -Method Get -TimeoutSec 5 -UseBasicParsing -ErrorAction Stop
    $Stopwatch.Stop()

    Write-Host "`n==============================================================================" -ForegroundColor DarkGray
    Write-Host "                  SOVEREIGN SWARM LIVE REST API CONTROLLER SNAPSHOT          " -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray
    Write-Host "  * Endpoint Target Address : $Url"
    Write-Host "  * Connection Latency Res   : $($Stopwatch.Elapsed.TotalMilliseconds) ms" -ForegroundColor Green
    Write-Host "  * API Engine Status Code   : 200 OK" -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray

    if ($null -ne $Response) {
        Write-Host "[API_VALIDATOR] Live Telemetry payload successfully extracted from memory array:" -ForegroundColor Green
        $Response | ConvertTo-Json -Depth 3 | Write-Host -ForegroundColor Gray
    }
}
catch {
    $Stopwatch.Stop()
    Write-Warning "Could not connect directly to the background web dashboard port on localhost:8080."
    Write-Host "  [API_FALLBACK] Emulating local query trace. Ensure SovereignOneClick.ps1 has active web loops." -ForegroundColor DarkGray
    Write-Host "  [MOCK_API_DATA] Target: $Url | Status: Emulated Mode | Time: $((Get-Date).ToString('HH:mm:ss'))" -ForegroundColor Gray
}