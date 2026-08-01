# ==============================================================================
# SECTION 16: LOCAL SYSTEM LOG QUERY ENGINE & SIEM LOG PARSER
# ==============================================================================
Write-Host "`n[LOG_QUERY] Extracting administrative platform records from the Windows Event channel..." -ForegroundColor Cyan

try {
    $EventLogMatches = Get-WinEvent -LogName "Application" -FilterHashtable @{ ProviderName = "SovereignEngine"; Id = 8150 } -MaxEvents 5 -ErrorAction Stop

    Write-Host "`n==============================================================================" -ForegroundColor DarkGray
    Write-Host "                EXTRACTED WINDOWS EVENT TRACKING ENTRIES (ID 8150)           " -ForegroundColor Green
    Write-Host "==============================================================================" -ForegroundColor DarkGray

    foreach ($Event in $EventLogMatches) {
        Write-Host "[Time Created]: $($Event.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))" -ForegroundColor Yellow
        Write-Host $Event.Message -ForegroundColor Gray
        Write-Host "------------------------------------------------------------------------------" -ForegroundColor DarkGray
    }
}
catch {
    Write-Warning "Could not read records directly from the native Windows Event channels."
    Write-Host "  [QUERY_FALLBACK] Emulating local query trace. To query live logs, verify console administrative rights." -ForegroundColor DarkGray
    Write-Host "  [MOCK_ENTRY] Time: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | Source: SovereignEngine | EventID: 8150" -ForegroundColor Gray
    Write-Host "  [MOCK_DATA] Message: SOVEREIGN RECOVERY PLATFORM SYSTEM STATUS REPORT - PASSING" -ForegroundColor DarkGray
}