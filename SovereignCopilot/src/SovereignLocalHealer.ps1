function Invoke-SovereignLocalHealer {
    param (
        [string]$TargetScriptPath
    )

    if (!(Test-Path $TargetScriptPath)) { return }

    $RawCode = Get-Content -Path $TargetScriptPath -Raw

    # 1. Native compiler-grade AST parse
    $Tokens = $null
    $Errors = $null
    [System.Management.Automation.Language.Parser]::ParseInput($RawCode, [ref]$Tokens, [ref]$Errors) | Out-Null

    if ($Errors.Count -eq 0) {
        Write-Host "[LOCAL_HEALER] Buffer is completely stable. No changes needed."
        return
    }

    Write-Host "[LOCAL_HEALER] Compiler caught $($Errors.Count) syntax faults. Initializing remediation..."
    $Buffer = $RawCode.Trim()

    # 2. Rule-based healing from AST error messages
    foreach ($Err in $Errors) {
        $Msg = $Err.Message

        if ($Msg -like "*Missing closing '*") {
            $Buffer += "'"
            Write-Host "  [HEALED] Closed missing single quote boundary."
        }
        if ($Msg -like '*Missing closing "*') {
            $Buffer += '"'
            Write-Host "  [HEALED] Closed missing double quote boundary."
        }
        if ($Msg -like "*Missing closing ')'*") {
            $Buffer += ")"
            Write-Host "  [HEALED] Balanced missing parenthesis."
        }
        if ($Msg -like "*Missing closing ']'*") {
            $Buffer += "]"
            Write-Host "  [HEALED] Balanced missing bracket."
        }
    }

    # 3. Fallback: linear brace stack unwinder
    $BraceStack = New-Object System.Collections.Generic.Stack[char]
    $InSingle = $false
    $InDouble = $false

    foreach ($C in $Buffer.ToCharArray()) {
        if ($C -eq "'" -and -not $InDouble) { $InSingle = -not $InSingle; continue }
        if ($C -eq '"' -and -not $InSingle) { $InDouble = -not $InDouble; continue }
        if ($InSingle -or $InDouble) { continue }
        if ($C -eq '{') { $BraceStack.Push('}') }
        if ($C -eq '}') { if ($BraceStack.Count -gt 0) { [void]$BraceStack.Pop() } }
    }

    while ($BraceStack.Count -gt 0) {
        $Buffer += "`n" + $BraceStack.Pop()
        Write-Host "  [HEALED] Unwound unclosed brace block."
    }

    # 4. Parenthesis stack unwinder
    $ParenStack = New-Object System.Collections.Generic.Stack[char]
    $InSingle = $false
    $InDouble = $false

    foreach ($C in $Buffer.ToCharArray()) {
        if ($C -eq "'" -and -not $InDouble) { $InSingle = -not $InSingle; continue }
        if ($C -eq '"' -and -not $InSingle) { $InDouble = -not $InDouble; continue }
        if ($InSingle -or $InDouble) { continue }
        if ($C -eq '(') { $ParenStack.Push(')') }
        if ($C -eq ')') { if ($ParenStack.Count -gt 0) { [void]$ParenStack.Pop() } }
    }

    while ($ParenStack.Count -gt 0) {
        $Buffer += $ParenStack.Pop()
        Write-Host "  [HEALED] Balanced missing parenthesis."
    }

    # 5. Bracket stack unwinder
    $BrackStack = New-Object System.Collections.Generic.Stack[char]
    $InSingle = $false
    $InDouble = $false

    foreach ($C in $Buffer.ToCharArray()) {
        if ($C -eq "'" -and -not $InDouble) { $InSingle = -not $InSingle; continue }
        if ($C -eq '"' -and -not $InSingle) { $InDouble = -not $InDouble; continue }
        if ($InSingle -or $InDouble) { continue }
        if ($C -eq '[') { $BrackStack.Push(']') }
        if ($C -eq ']') { if ($BrackStack.Count -gt 0) { [void]$BrackStack.Pop() } }
    }

    while ($BrackStack.Count -gt 0) {
        $Buffer += $BrackStack.Pop()
        Write-Host "  [HEALED] Balanced missing bracket."
    }

    # 6. Final verification pass
    $CheckTokens = $null
    $CheckErrors = $null
    [System.Management.Automation.Language.Parser]::ParseInput($Buffer, [ref]$CheckTokens, [ref]$CheckErrors) | Out-Null

    if ($CheckErrors.Count -eq 0) {
        $Buffer | Out-File -FilePath $TargetScriptPath -Encoding utf8 -Force
        Write-Host "[SUCCESS] Buffer fully stabilized locally with zero network/binary dependencies."
    } else {
        Write-Host "[LOCAL_HEALER] Complex malformation remains. $($CheckErrors.Count) faults still active."
    }
}

# CLI entry point
if ($MyInvocation.MyCommand.CommandType -eq 'ExternalScript' -or $PSBoundParameters.Count -gt 0) {
    Invoke-SovereignLocalHealer @PSBoundParameters
}