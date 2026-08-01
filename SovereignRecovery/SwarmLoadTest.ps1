# ==============================================================================
# SECTION 13: HIGH-THROUGHPUT LOAD TESTING & AUTOMATED INGESTION STRESS SUITE
# ==============================================================================
Write-Host "`n[LOAD_TEST] Spinning up multi-threaded background ingestion workers..." -ForegroundColor Cyan

$InboundPath = "C:\RawrXD\InboundStream"
if (-not (Test-Path $InboundPath)) {
    New-Item -ItemType Directory -Path $InboundPath -Force | Out-Null
}

$PayloadTemplates = @(
    "Write-Host 'Test Payload Ingestion Pass'"
    "if (`$true) { Write-Host 'Truncated brace trap'"
    "& { Write-Host 'Dangling single-quote string literal"
)

0..249 | ForEach-Object -Parallel {
    $LocalTemplates = $using:PayloadTemplates
    $LocalRand = Get-Random -Minimum 0 -Maximum 3
    $BasePayload = $LocalTemplates[$LocalRand]

    if ((Get-Random -Minimum 0 -Maximum 2) -eq 0) {
        $BasePayload += "{"
    }

    $TimestampText = (Get-Date -Format "yyyyMMddHHmmssffff")
    $TargetFileName = "stress_log_${TimestampText}_${_}.txt"
    $FullInboundPath = Join-Path ($using:InboundPath) $TargetFileName

    $BasePayload | Out-File -FilePath $FullInboundPath -Encoding utf8 -Force
} -ThrottleLimit 25

Write-Host "[LOAD_TEST] 250 test files successfully flushed into $InboundPath" -ForegroundColor Green