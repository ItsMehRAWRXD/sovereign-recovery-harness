# ==============================================================================
# SECTION 35: ZERO-DEPENDENCY SELF-HEALING AST ENGINE
# ==============================================================================
function Invoke-SovereignLocalHealer {
    param([string]$TargetScriptPath)

    if (-not (Test-Path $TargetScriptPath)) { return }
    $RawCode = Get-Content -Path $TargetScriptPath -Raw

    # 1. Fire the native compiler parser to map structural traps
    $Tokens = $null; $Errors = $null
    $AST = [System.Management.Automation.Language.Parser]::ParseInput($RawCode, [ref]$Tokens, [ref]$Errors)

    if ($Errors.Count -eq 0) {
        Write-Host "[LOCAL_HEALER] Buffer is completely stable. No changes needed." -ForegroundColor Green
        return
    }

    Write-Host "[LOCAL_HEALER] Compiler caught $($Errors.Count) syntax faults. Initializing remediation..." -ForegroundColor Yellow
    $Buffer = $RawCode.Trim()

    # 2. Extract precise error indicators to target specific syntax leaks
    foreach ($Err in $Errors) {
        $Msg = $Err.Message

        # Rule A: Sealing unclosed string literals
        if ($Msg -like "*Missing closing '*'") {
            $Buffer += "'"
            Write-Host "  [HEALED] Closed missing single quote boundary." -ForegroundColor DarkYellow
        }
        if ($Msg -like '*Missing closing "*') {
            $Buffer += '"'
            Write-Host "  [HEALED] Closed missing double quote boundary." -ForegroundColor DarkYellow
        }

        # Rule B: Re-balancing statement structure syntax traps
        if ($Msg -like "*Missing closing '*'") {
            $Buffer += ")"
            Write-Host "  [HEALED] Balanced missing parenthesis marker." -ForegroundColor DarkYellow
        }
        if ($Msg -like "*Missing closing '*'") {
            $Buffer += "]"
            Write-Host "  [HEALED] Balanced missing brackets marker." -ForegroundColor DarkYellow
        }
    }

    # 3. Fallback to the Layer 2 linear brace unwinder to trap trailing blocks
    $BraceStack = New-Object System.Collections.Generic.Stack[char]
    foreach ($C in $Buffer.ToCharArray()) {
        if ($C -eq "{") { $BraceStack.Push("}") }
        if ($C -eq "}") { if ($BraceStack.Count -gt 0) { [void]$BraceStack.Pop() } }
    }
    while ($BraceStack.Count -gt 0) {
        $Buffer += "`n" + $BraceStack.Pop()
        Write-Host "  [HEALED] Unwound unclosed statement block layer." -ForegroundColor DarkYellow
    }

    # 4. Final Verification Pass to ensure structural compliance
    $CheckTokens = $null; $CheckErrors = $null
    [System.Management.Automation.Language.Parser]::ParseInput($Buffer, [ref]$CheckTokens, [ref]$CheckErrors) | Out-Null

    if ($CheckErrors.Count -eq 0) {
        $Buffer | Out-File -FilePath $TargetScriptPath -Encoding utf8 -Force
        Write-Host "[SUCCESS] Buffer fully stabilized locally with zero network/binary dependencies." -ForegroundColor Green
    } else {
        Write-Host "[LOCAL_HEALER] Complex malformation detected. Passing to secondary pipeline layout." -ForegroundColor Red
    }
}