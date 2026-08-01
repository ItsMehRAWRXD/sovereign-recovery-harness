function Test-SovereignSecurityGate {
    param([string]$ExecutablePayload)

    $ForbiddenPatterns = @(
        "Remove-Item\s+.*-Recurse\s+.*-Force"
        "format-volume"
        "net\s+user\s+.*\s+.*\/add"
        "\[System\.Reflection\.Assembly\]::Load"
        "Invoke-Expression\s+.*http"
        "Start-Process\s+.*cmd\.exe"
        "reg\s+add\s+.*HKLM"
    )

    foreach ($Pattern in $ForbiddenPatterns) {
        if ($ExecutablePayload -match $Pattern) {
            Write-Host "  [BLOCKED] Malicious pattern detected: $Pattern" -ForegroundColor Red
            return $false
        }
    }

    return $true
}

# CLI entry
if ($args.Count -gt 0) {
    $Payload = $args[0]
    if (Test-SovereignSecurityGate -ExecutablePayload $Payload) {
        Write-Host "[SECURITY_GATE] Payload cleared." -ForegroundColor Green
        exit 0
    } else {
        exit 1
    }
}