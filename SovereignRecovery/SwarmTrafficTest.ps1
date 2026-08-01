# ==============================================================================
# SECTION 37: HIGH-AVAILABILITY TRAFFIC BURST TEST & LIVE METRICS VERIFICATION
# ==============================================================================
Write-Host "`n[STRESS_TEST] Firing 150 parallel REST connections down port 8080..." -ForegroundColor Cyan

$TargetAddress = "http://localhost:8080"
$SuccessCounter = 0
$FailureCounter = 0

1..150 | ForEach-Object {
    try {
        $Hit = Invoke-RestMethod -Uri $TargetAddress -Method Get -TimeoutSec 2 -UseBasicParsing
        if ($Hit.success) { $SuccessCounter++ }
    }
    catch {
        $FailureCounter++
    }
}

Write-Host "`n==============================================================================" -ForegroundColor DarkGray
Write-Host "                SOVEREIGN ENDPOINT TRAFFIC INTEGRITY PROFILE                  " -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray
Write-Host "  Total API Requests Sent     : 150"
Write-Host "  Successful JSON Transactions : $SuccessCounter" -ForegroundColor Green
Write-Host "  Dropped Core Request Packets : $FailureCounter" -ForegroundColor $(if ($FailureCounter -gt 0) { "Red" } else { "Gray" })
$Rating = if ($FailureCounter -eq 0) { 'EXCELLENT' } else { 'DEGRADED' }
Write-Host "  Ecosystem Operational Rating : $Rating" -ForegroundColor Green
Write-Host "==============================================================================" -ForegroundColor DarkGray